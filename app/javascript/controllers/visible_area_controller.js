import { Controller } from "@hotwired/stimulus"

// A phone's keyboard covers the bottom of the page without resizing it. Put this on a window's
// full-screen backdrop to pad it by what's covered, so the window moves and shrinks to stay in view.
export default class extends Controller {
  connect() {
    this.fit = this.fit.bind(this);
    window.visualViewport?.addEventListener("resize", this.fit);
    window.visualViewport?.addEventListener("scroll", this.fit);
  }

  disconnect() {
    window.visualViewport?.removeEventListener("resize", this.fit);
    window.visualViewport?.removeEventListener("scroll", this.fit);
  }

  fit() {
    const { height, offsetTop, scale } = window.visualViewport;
    // zooming in also shrinks the visible area, but should zoom the window, not resize it
    const below = scale > 1.01 ? 0 : Math.round(this.element.clientHeight - offsetTop - height);
    const covered = below > 0;

    this.element.style.paddingTop = covered ? `${offsetTop + 8}px` : "";
    this.element.style.paddingBottom = covered ? `${below + 8}px` : "";
    if (covered && this.element.contains(document.activeElement)) {
      document.activeElement.scrollIntoView({ block: "center" });
    }
  }
}
