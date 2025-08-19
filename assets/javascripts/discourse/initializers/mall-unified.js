
import { apiInitializer } from "discourse/lib/api";

export default apiInitializer("1.8.0", (api) => {
  const siteSettings = api.container.lookup("service:site-settings");
  const EMBED = !!siteSettings.mall_embed_in_list;

  const TABS = [
    { key: "mall",  label: "商城",  path: "/mall" },
    { key: "admin", label: "管理",  path: "/mall/admin", adminOnly: true },
  ];

  const getNav = () =>
    document.querySelector(".navigation-container .nav") ||
    document.querySelector(".nav-pills");

  const getListArea = () =>
    document.querySelector("#list-area") || document.querySelector(".list-area");

  const inDiscovery = () => !!getNav() && !!getListArea();

  function ensureTabs() {
    const nav = getNav();
    if (!nav) return;
    const currentUser = api.getCurrentUser && api.getCurrentUser();

    TABS.forEach((t) => {
      if (t.adminOnly && !(currentUser && currentUser.admin)) return;
      if (nav.querySelector(`.mall-nav-tab[data-tab-key="${t.key}"]`)) return;

      const li = document.createElement("li");
      li.className = "nav-item mall-nav-tab";
      li.dataset.tabKey = t.key;

      const a = document.createElement("a");
      a.textContent = t.label;
      a.setAttribute("role", "tab");
      if (EMBED) {
        a.href = `/latest?${t.key}=1`;
        a.addEventListener("click", (e) => {
          if (!inDiscovery()) return;
          e.preventDefault();
          activateTab(t.key, t.path);
          const u = new URL(window.location.href);
          TABS.forEach((x) => u.searchParams.delete(x.key));
          u.searchParams.set(t.key, "1");
          history.pushState({ mallEmbed: { tab: t.key, path: t.path } }, "", u.toString());
        });
      } else {
        a.href = t.path; // full page
        a.setAttribute("data-auto-route", "false");
        a.setAttribute("data-reload", "true");
      }
      li.appendChild(a);
      nav.appendChild(li);
    });
  }

  function setExclusiveUnderline(key) {
    const nav = getNav();
    if (!nav) return;
    nav.querySelectorAll(".nav-item.active, li.active").forEach((item) => {
      item.classList.remove("active");
      const a = item.querySelector("a");
      if (a) { a.classList.remove("active"); a.removeAttribute("aria-current"); }
    });
    const li = nav.querySelector(`.mall-nav-tab[data-tab-key="${key}"]`);
    const a = li && li.querySelector("a");
    if (li && a) {
      li.classList.add("active");
      a.classList.add("active");
      a.setAttribute("aria-current", "page");
    }
  }

  function restoreListArea() {
    const list = getListArea();
    if (!list) return;
    Array.from(list.children).forEach((el) => {
      if (el.id === "mall-admin-embed") el.style.display = "none";
      else el.style.removeProperty("display");
    });
    const nav = getNav();
    if (nav) {
      nav.querySelectorAll(".mall-nav-tab").forEach((li) => {
        li.classList.remove("active");
        const a = li.querySelector("a"); if (a) { a.classList.remove("active"); a.removeAttribute("aria-current"); }
      });
    }
  }

  async function fetchAndExtract(url) {
    const res = await fetch(url, { credentials: "same-origin" });
    const txt = await res.text();
    const doc = new DOMParser().parseFromString(txt, "text/html");
    const cont = doc.querySelector(".wrap .container") || doc.querySelector(".container") || doc.body;
    return cont ? cont.innerHTML : "<div class='mall-embed-loading'>empty</div>";
  }

  function wireLinksAndForms(root) {
    root.querySelectorAll("a[href]").forEach((a) => {
      const href = a.getAttribute("href"); if (!href) return;
      if (!href.startsWith("/mall")) return;
      a.addEventListener("click", (e) => {
        e.preventDefault();
        const key = href.startsWith("/mall/admin") ? "admin" : "mall";
        loadPathIntoList(href, key);
        const u = new URL(window.location.href);
        TABS.forEach((x) => u.searchParams.delete(x.key));
        u.searchParams.set(key, "1");
        history.pushState({ mallEmbed: { tab: key, path: href } }, "", u.toString());
      });
    });
    root.querySelectorAll("form").forEach((form) => {
      const action = form.getAttribute("action") || ""; if (!action.startsWith("/mall")) return;
      form.addEventListener("submit", async (e) => {
        e.preventDefault();
        const fd = new FormData(form);
        const method = (form.getAttribute("method") || "GET").toUpperCase();
        let target = action;
        const opts = { method, credentials: "same-origin" };
        if (method === "GET") {
          const u = new URL(target, window.location.origin);
          for (const [k, v] of fd.entries()) u.searchParams.append(k, v);
          await loadPathIntoList(u.pathname + (u.search || ""), action.startsWith("/mall/admin") ? "admin" : "mall");
          return;
        } else {
          opts.body = fd;
        }
        const res = await fetch(target, opts);
        const url = new URL(res.url, window.location.origin);
        const finalPath = url.pathname + (url.search || "");
        await loadPathIntoList(finalPath, finalPath.startsWith("/mall/admin") ? "admin" : "mall");
        const u = new URL(window.location.href);
        const key = finalPath.startsWith("/mall/admin") ? "admin" : "mall";
        TABS.forEach((x) => u.searchParams.delete(x.key));
        u.searchParams.set(key, "1");
        history.pushState({ mallEmbed: { tab: key, path: finalPath } }, "", u.toString());
      });
    });
  }

  function showEmbed(html) {
    const list = getListArea(); if (!list) return;
    let wrap = list.querySelector("#mall-admin-embed");
    if (!wrap) { wrap = document.createElement("div"); wrap.id = "mall-admin-embed"; wrap.className = "mall-embed-wrapper"; list.appendChild(wrap); }
    Array.from(list.children).forEach((el) => { el.style.display = el === wrap ? "" : "none"; });
    wrap.innerHTML = html || "<div class='mall-embed-loading'>empty</div>";
    wireLinksAndForms(wrap);
  }

  async function loadPathIntoList(path, key) {
    const list = getListArea(); if (!list) return;
    let wrap = list.querySelector("#mall-admin-embed");
    if (!wrap) { wrap = document.createElement("div"); wrap.id = "mall-admin-embed"; wrap.className = "mall-embed-wrapper"; list.appendChild(wrap); }
    wrap.innerHTML = "<div class='mall-embed-loading'>加载中…</div>";
    Array.from(list.children).forEach((el) => { el.style.display = el === wrap ? "" : "none"; });
    try { const html = await fetchAndExtract(path); showEmbed(html); setExclusiveUnderline(key); }
    catch(e) { showEmbed("<div class='mall-embed-loading'>加载失败</div>"); console.error("Mall embed error:", e); }
  }

  function activateTab(key, path) {
    if (EMBED) loadPathIntoList(path, key);
  }

  function syncFromURL() {
    if (!EMBED) return;
    if (!inDiscovery()) return;
    const u = new URL(window.location.href);
    let key = null;
    if (u.searchParams.get("mall") === "1") key = "mall";
    if (u.searchParams.get("admin") === "1") key = "admin";
    if (key) {
      const state = history.state && history.state.mallEmbed;
      const path = (state && state.path) || (key === "admin" ? "/mall/admin" : "/mall");
      activateTab(key, path);
    } else {
      restoreListArea();
    }
  }

  // init
  if (inDiscovery()) {
    ensureTabs();
    syncFromURL();
  }
  api.onPageChange(() => {
    if (!inDiscovery()) return;
    ensureTabs();
    syncFromURL();
  });
  window.addEventListener("popstate", () => {
    if (!inDiscovery()) return;
    syncFromURL();
  });
});
