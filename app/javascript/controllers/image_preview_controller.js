import { Controller } from "@hotwired/stimulus"

// Shows an image as soon as it's chosen in a file field, before the form is saved. Clearing the
// field brings back the image that was there.
export default class extends Controller {
  static targets = [ "image" ];

  connect() {
    this.originalSrc = this.imageTarget.getAttribute("src");
  }

  disconnect() {
    this.release();
  }

  show({ currentTarget }) {
    this.release();

    const file = currentTarget.files[0];
    if (file) { this.url = URL.createObjectURL(file); }

    const src = this.url || this.originalSrc;
    if (src) { this.imageTarget.src = src; }
    this.imageTarget.classList.toggle("hidden", !src);
  }

  release() {
    if (this.url) { URL.revokeObjectURL(this.url); }
    this.url = null;
  }
}
