import { Controller } from "@hotwired/stimulus"

// The main menu: the side one on tablets and desktops, the drop-down one on phones, and the phones'
// "back to top" button. See "Main menu" in application.css.
export default class extends Controller {
  static targets = ["account", "backToTop", "main", "phoneMenu", "phoneNav", "phoneToggle"];

  AUTO_TOGGLE_WIDTH = 1000;

  connect() {
    this.width = null;
    this.path = window.location.pathname;
    this.resizeObserver = new ResizeObserver(() => this.fitWindow());
    this.resizeObserver.observe(window.document.body);
  }

  disconnect() {
    this.resizeObserver.disconnect();
  }

  // Open where there's room, collapsed where there isn't. Only a change of width counts: phones and
  // tablets change height all the time as their toolbars come and go.
  fitWindow() {
    if (window.innerWidth === this.width) { return; }

    this.width = window.innerWidth;
    document.body.classList.toggle("sidebar-open", this.width >= this.AUTO_TOGGLE_WIDTH);
    this.closePhoneMenu();
    this.placeBackToTop();
  }

  toggle() {
    document.body.classList.toggle("sidebar-open");
    this.closeAccountMenus();
  }

  activate(event) {
    this.element.querySelectorAll("[data-sidebar-class]").forEach((link) => {
      document.body.classList.remove(link.dataset.sidebarClass);
    });

    document.body.classList.add(event.currentTarget.dataset.sidebarClass);
    this.closePhoneMenu();
    this.closeAccountMenus();
  }

  togglePhoneMenu() {
    this.showPhoneMenu(this.phoneMenuTarget.hidden);
  }

  closePhoneMenu() {
    this.showPhoneMenu(false);
  }

  showPhoneMenu(open) {
    if (!this.hasPhoneMenuTarget) { return; }

    this.phoneMenuTarget.hidden = !open;
    this.phoneToggleTarget.setAttribute("aria-expanded", open);
    this.phoneNavTarget.classList.toggle("z-40", open);
    this.phoneNavTarget.classList.toggle("z-20", !open);
    if (open) { this.closeAccountMenus(); }
  }

  closeAccountMenus(except = null) {
    this.accountTargets.forEach((menu) => { if (menu !== except) { menu.open = false; } });
  }

  // A click anywhere else closes whatever is open.
  clickAway(event) {
    const account = this.accountTargets.find((menu) => menu.contains(event.target));
    this.closeAccountMenus(account);
    if (account || !this.hasPhoneNavTarget || !this.phoneNavTarget.contains(event.target)) { this.closePhoneMenu(); }
    this.placeBackToTop();
  }

  escape() {
    this.closePhoneMenu();
    this.closeAccountMenus();
  }

  // A new page starts at its top, where the phones' bar is; <main> does the scrolling, so browsers
  // don't do it for us.
  pageLoaded(event) {
    if (event.target.id !== "main" || !event.target.src) { return; }

    const path = new URL(event.target.src, window.location.href).pathname;
    if (path !== this.path) { this.mainTarget.scrollTop = 0; }
    this.path = path;
    this.placeBackToTop();
  }

  backToTop() {
    const still = window.matchMedia("(prefers-reduced-motion: reduce)").matches;
    this.mainTarget.scrollTo({ top: 0, behavior: still ? "auto" : "smooth" });
  }

  // Shown once the page has scrolled a screen, clear of anything pinned to the bottom.
  placeBackToTop() {
    if (this.placing) { return; }

    this.placing = requestAnimationFrame(() => {
      this.placing = null;
      if (!this.hasBackToTopTarget) { return; }

      const button = this.backToTopTarget;
      button.hidden = this.mainTarget.scrollTop < this.mainTarget.clientHeight;
      if (button.hidden) { return; }

      const pinned = [...this.mainTarget.querySelectorAll(".sticky[class*='bottom-'], .fixed[class*='bottom-']")]
        .filter((bar) => bar !== button)
        .map((bar) => bar.getBoundingClientRect())
        .filter((box) => box.height > 0 && box.bottom <= window.innerHeight + 1 && box.bottom >= window.innerHeight - 32)
        .map((box) => window.innerHeight - box.top);
      button.style.bottom = `${Math.max(8, ...pinned) + 12}px`;
    });
  }
}
