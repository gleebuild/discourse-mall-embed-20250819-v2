
# frozen_string_literal: true
# name: discourse-mall-embed-20250819-v2
# about: Mall system (products, coupons, cart, orders, mock WeChat Pay) + admin + in-list embed
# version: 0.2.0
# required_version: 3.0.0

enabled_site_setting :mall_enabled
register_asset 'stylesheets/common/mall.css', :desktop

after_initialize do
  module ::Mall; end
  class ::Mall::Engine < ::Rails::Engine; engine_name 'mall'; isolate_namespace Mall; end

  class ::Mall::Product < ::ActiveRecord::Base
    self.table_name = 'mall_products'
    validates :name, presence: true
    validates :price_cents, numericality: { greater_than_or_equal_to: 0 }
    def price_display; (price_cents.to_i / 100.0).round(2); end
  end

  class ::Mall::Coupon < ::ActiveRecord::Base
    self.table_name = 'mall_coupons'
    validates :code, presence: true, uniqueness: true
    def valid_now?; (!expires_at || expires_at > Time.now) && (usage_limit.nil? || used_count.to_i < usage_limit.to_i); end
    def apply_to(amount_cents)
      return 0 unless valid_now?
      if kind == 'percent'; (amount_cents.to_i * percent.to_i / 100.0).round
      else; [amount_cents.to_i, amount_cents.to_i].min; end
    end
  end

  class ::Mall::Order < ::ActiveRecord::Base
    self.table_name = 'mall_orders'
    has_many :payments, class_name: 'Mall::Payment', foreign_key: 'order_id'
    validates :number, presence: true, uniqueness: true
    def paid?; status == 'paid'; end
  end

  class ::Mall::Payment < ::ActiveRecord::Base
    self.table_name = 'mall_payments'
    belongs_to :order, class_name: 'Mall::Order'
  end

  class ::Mall::Log < ::ActiveRecord::Base
    self.table_name = 'mall_logs'
  end

  def self.mall_log(area, msg)
    Mall::Log.create!(area: area, level: 'info', message: msg.to_s)
  rescue => e
    Rails.logger.warn("mall_log failed: #{e}")
  end
  def self.cart(session); session[:mall_cart] ||= { items: [] }; session[:mall_cart]; end
  def self.cart_total_cents(session); cart(session)[:items].sum { |it| it[:price_cents].to_i * it[:qty].to_i }; end

  class ::Mall::BaseController < ::ApplicationController
    layout 'no_ember'
    skip_before_action :ensure_logged_in, raise: false
    skip_before_action :redirect_to_login_if_required, raise: false
    def append_logs; @logs = Mall::Log.order(created_at: :desc).limit(50); end
  end

  class ::Mall::StoreController < ::Mall::BaseController
    before_action :append_logs
    def index; @products = Mall::Product.order(created_at: :desc); Mall.mall_log('store','visit mall index'); render :index; end
    def product; @product = Mall::Product.find(params[:id]); Mall.mall_log('store',"view product #{@product.id}"); render :product; end
    def cart; @cart = Mall.cart(session); Mall.mall_log('store','view cart'); render :cart; end
    def add_to_cart
      p = Mall::Product.find(params[:product_id]); qty = params[:qty].to_i; qty = 1 if qty<=0
      Mall.cart(session)[:items] << { product_id: p.id, name: p.name, price_cents: p.price_cents, qty: qty }
      Mall.mall_log('store',"add to cart product=#{p.id} qty=#{qty}"); redirect_to '/mall/cart'
    end
    def apply_coupon
      code = params[:coupon].to_s.strip; c = Mall::Coupon.find_by(code: code)
      if c && c.valid_now?; session[:mall_coupon]=code; Mall.mall_log('store',"apply coupon #{code}"); flash[:success]='优惠券已应用'
      else; session[:mall_coupon]=nil; flash[:error]='优惠券不可用'; end
      redirect_to '/mall/cart'
    end
    def checkout
      cart = Mall.cart(session); if cart[:items].empty?; flash[:error]='购物车为空'; return redirect_to '/mall'; end
      subtotal = Mall.cart_total_cents(session); discount=0
      if session[:mall_coupon].present?; c = Mall::Coupon.find_by(code: session[:mall_coupon]); discount = c&.apply_to(subtotal).to_i; end
      total = [subtotal-discount,0].max; number = "M#{Time.now.strftime('%Y%m%d%H%M%S')}#{rand(1000..9999)}"
      order = Mall::Order.create!(number:number,status:'pending',items_json:cart[:items].to_json,sub_total_cents:subtotal,discount_cents:discount,total_cents:total,shipping_json:params.permit(:name,:phone,:country,:province,:city,:address).to_h.to_json,user_id:current_user&.id)
      Mall.mall_log('store',"create order #{order.number} total=#{total}"); redirect_to "/mall/pay/wechat?number=#{order.number}"
    end
  end

  class ::Mall::PayController < ::Mall::BaseController
    before_action :append_logs
    def wechat
      @order = Mall::Order.find_by(number: params[:number]); raise Discourse::NotFound unless @order
      Mall.mall_log('pay',"prepare wechat pay order=#{@order.number} total=#{@order.total_cents}")
      if SiteSetting.mall_wechat_mock
        @order.update!(status:'paid'); Mall::Payment.create!(order_id:@order.id,provider:'wechat',status:'succeeded',transaction_id:"MOCK-#{SecureRandom.hex(8)}",raw_json:'{}')
        Mall.mall_log('pay',"MOCK paid order=#{@order.number}"); render :paid and return
      end
      render :wechat
    end
  end

  class ::Mall::AdminController < ::Mall::BaseController
    before_action :ensure_admin; before_action :append_logs
    def ensure_admin; raise Discourse::InvalidAccess.new unless current_user&.admin?; end
    def index; render :index; end
    def products; @products=Mall::Product.order(created_at: :desc); render :products; end
    def new_product; @product=Mall::Product.new; render :new_product; end
    def create_product; p=Mall::Product.create!(params.require(:product).permit(:name,:description,:price_cents,:currency,:stock)); Mall.mall_log('admin',"create product #{p.id}"); redirect_to '/mall/admin/products'; end
    def edit_product; @product=Mall::Product.find(params[:id]); render :edit_product; end
    def update_product; p=Mall::Product.find(params[:id]); p.update!(params.require(:product).permit(:name,:description,:price_cents,:currency,:stock)); Mall.mall_log('admin',"update product #{p.id}"); redirect_to '/mall/admin/products'; end
    def coupons; @coupons=Mall::Coupon.order(created_at: :desc); render :coupons; end
    def new_coupon; @coupon=Mall::Coupon.new; render :new_coupon; end
    def create_coupon; c=Mall::Coupon.create!(params.require(:coupon).permit(:code,:kind,:amount_cents,:percent,:expires_at,:usage_limit)); Mall.mall_log('admin',"create coupon #{c.code}"); redirect_to '/mall/admin/coupons'; end
    def orders; @orders=Mall::Order.order(created_at: :desc); render :orders; end
    def payments; @payments=Mall::Payment.order(created_at: :desc); render :payments; end
    def settings; render :settings; end
  end

  Mall::Engine.routes.draw do
    get '/' => 'store#index'
    get '/product/:id' => 'store#product'
    post '/cart/add' => 'store#add_to_cart'
    get '/cart' => 'store#cart'
    post '/cart/apply_coupon' => 'store#apply_coupon'
    post '/checkout' => 'store#checkout'
    get '/pay/wechat' => 'pay#wechat'
    get '/admin' => 'admin#index'
    get '/admin/products' => 'admin#products'
    get '/admin/products/new' => 'admin#new_product'
    post '/admin/products' => 'admin#create_product'
    get '/admin/products/:id/edit' => 'admin#edit_product'
    post '/admin/products/:id' => 'admin#update_product'
    get '/admin/coupons' => 'admin#coupons'
    get '/admin/coupons/new' => 'admin#new_coupon'
    post '/admin/coupons' => 'admin#create_coupon'
    get '/admin/orders' => 'admin#orders'
    get '/admin/payments' => 'admin#payments'
    get '/admin/settings' => 'admin#settings'
  end
  Discourse::Application.routes.append { mount ::Mall::Engine, at: '/mall' }
end
