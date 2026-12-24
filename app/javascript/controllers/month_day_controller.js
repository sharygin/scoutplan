import { Controller } from "@hotwired/stimulus"

// The month on a phone: tapping a day lists its events below the grid
export default class extends Controller {
  static targets = ["day", "events"]

  choose(event) {
    const { date } = event.currentTarget.dataset
    this.dayTargets.forEach((day) => day.setAttribute("aria-pressed", day.dataset.date === date))
    this.eventsTargets.forEach((list) => list.classList.toggle("hidden", list.dataset.date !== date))
  }
}
