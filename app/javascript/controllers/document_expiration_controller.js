import { Controller } from "@hotwired/stimulus"

// Asks for a date once "On a date…" is picked, when several documents are edited together
export default class extends Controller {
  static targets = ["date"]

  update() {
    const wanted = this.element.querySelector("input[type=radio]:checked").value === "date"
    this.dateTarget.hidden = !wanted
    this.dateTarget.required = wanted
  }
}
