import { Controller } from "@hotwired/stimulus"

// Keeps the "Ready to import" count of family links in step with the ticks
export default class extends Controller {
  static targets = ["link", "total"]

  count() {
    const n = this.linkTargets.filter((box) => box.checked).length
    this.totalTarget.textContent = `${n} family ${n === 1 ? "link" : "links"}`
  }
}
