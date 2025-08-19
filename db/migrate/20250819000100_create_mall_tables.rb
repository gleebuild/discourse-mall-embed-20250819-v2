
# frozen_string_literal: true
class CreateMallTables < ActiveRecord::Migration[7.0]
  def change
    create_table :mall_products do |t|
      t.string :name, null: false
      t.text :description
      t.integer :price_cents, null: false, default: 0
      t.string :currency, null: false, default: 'CNY'
      t.integer :stock, null: false, default: 0
      t.text :options_json
      t.text :images_json
      t.timestamps
    end
    create_table :mall_coupons do |t|
      t.string :code, null: false
      t.string :kind, null: false, default: 'percent'
      t.integer :amount_cents
      t.integer :percent
      t.datetime :expires_at
      t.integer :usage_limit
      t.integer :used_count, default: 0
      t.timestamps
    end
    add_index :mall_coupons, :code, unique: true
    create_table :mall_orders do |t|
      t.string :number, null: false
      t.string :status, null: false, default: 'pending'
      t.text :items_json
      t.integer :sub_total_cents, default: 0
      t.integer :discount_cents, default: 0
      t.integer :total_cents, default: 0
      t.text :shipping_json
      t.integer :user_id
      t.timestamps
    end
    add_index :mall_orders, :number, unique: true
    create_table :mall_payments do |t|
      t.integer :order_id, null: false
      t.string :provider, null: false
      t.string :status, null: false, default: 'pending'
      t.string :transaction_id
      t.text :raw_json
      t.timestamps
    end
    add_index :mall_payments, :order_id
    create_table :mall_logs do |t|
      t.string :area
      t.string :level
      t.text :message
      t.timestamps
    end
  end
end
