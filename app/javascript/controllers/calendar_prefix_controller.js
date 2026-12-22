import { Controller } from "@hotwired/stimulus"

// Unit Settings → Calendar: shows how an event title will look as the prefix is edited
export default class extends Controller {
  static targets = ["switch", "prefix", "example"]
  static values = { title: String }

  connect() {
    this.update()
  }

  update() {
    const on = this.switchTarget.checked
    const prefix = this.prefixTarget.value.trim() || this.prefixTarget.placeholder

    this.prefixTarget.classList.toggle("hidden", !on)
    this.exampleTarget.textContent = on ? `${prefix} - ${this.titleValue}` : this.titleValue
  }
}
