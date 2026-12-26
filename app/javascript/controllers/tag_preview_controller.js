import { Controller } from "@hotwired/stimulus"

// The tag manager's form: shows the tag as it will look with this name, color and icon (#61)
export default class extends Controller {
  static targets = [ "name", "icon", "tag", "tagName", "tagIcon" ];

  update() {
    this.tagNameTarget.textContent = this.nameTarget.value.trim() || this.nameTarget.dataset.placeholder;

    const color = this.element.querySelector("input[type=radio]:checked");
    this.tagTarget.style.cssText = color?.dataset.style || this.tagTarget.dataset.automatic;

    // Font Awesome replaces the element with a picture, so each icon needs a new one
    const name = this.iconTarget.value.trim().toLowerCase().split(/\s+/).pop().replace(/^fa-/, "").replace(/[^a-z0-9-]/g, "");
    if (name === this.shown) return;

    this.shown = name;
    const icon = document.createElement("i");
    icon.className = `fa-regular fa-fw fa-${name || "tag"}`;
    this.tagIconTarget.replaceChildren(icon);
  }
}
