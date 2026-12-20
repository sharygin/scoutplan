import { Controller } from "@hotwired/stimulus"

// On a shift event, someone marked Going! needs at least one time slot (#69). Each person's first
// slot checkbox carries the browser's validity, so the form won't submit until they pick one or
// choose Regrets; the inline message stands in for the browser's own bubble, which would point
// at a visually hidden checkbox.
export default class extends Controller {
  connect() {
    this.form = this.element.closest("form")
    this.form?.addEventListener("invalid", this.showMessage, true)
    this.update()
  }

  disconnect() {
    this.form?.removeEventListener("invalid", this.showMessage, true)
  }

  update() {
    this.element.querySelectorAll(".member-rsvp-item").forEach((item) => {
      const slots = item.querySelector("[data-rsvp-shifts]")
      if (!slots) return

      const boxes = [...slots.querySelectorAll("input[type=checkbox]")]
      const going = item.querySelector("input[type=radio][value=accepted]")?.checked
      const missing = going && !boxes.some((box) => box.checked)
      const message = slots.querySelector(".rsvp-shift-error")

      boxes[0]?.setCustomValidity(missing ? message.textContent.trim() : "")
      if (!missing) message.classList.add("hidden")
    })
  }

  showMessage = (event) => {
    const slots = event.target.closest("[data-rsvp-shifts]")
    if (!slots || !this.element.contains(slots)) return

    event.preventDefault()
    slots.querySelector(".rsvp-shift-error").classList.remove("hidden")
  }
}
