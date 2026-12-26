import { Controller } from "@hotwired/stimulus"
import { FetchRequest } from "@rails/request.js"

// Keeps what an organizer moves on the event dashboard until they save (#29). The changes so far are
// the hidden fields of the form at the bottom. Each new one is sent with them, and the server answers
// with the dashboard as it would be and the form with the new list. Nothing is saved until the form is.
export default class extends Controller {
  static targets = ["form", "save"]
  static values = { url: String, leave: String }

  initialize() {
    this.queue = Promise.resolve()
  }

  move({ detail: { member, response } }) {
    this.add({ change: "move", member, response })
  }

  job({ params: { job, member, state } }) {
    this.add({ change: "job", job, member, state })
  }

  assign(event) {
    const member = event.target.querySelector("select").value
    if (member) this.add({ change: "job", job: event.params.job, member, state: "confirmed" })
  }

  undo({ params: { member } }) {
    this.add({ change: "undo", member })
  }

  cancel() {
    this.queue = this.queue.then(() => this.preview(new FormData()))
  }

  // Another form on the dashboard, a family's RSVPs or a payment, has redrawn it as saved
  redraw({ target }) {
    if (this.pending && target !== this.formTarget && this.element.parentElement.contains(target)) this.add({})
  }

  // One at a time, as each needs the list the one before came back with
  add(change) {
    this.queue = this.queue.then(() => {
      const body = new FormData(this.formTarget)
      Object.entries(change).forEach(([name, value]) => body.append(name, value))
      return this.preview(body)
    })
  }

  async preview(body) {
    this.saveTargets.forEach((button) => { button.disabled = true })
    body.delete("authenticity_token") // sent as a header
    const redrawn = new Promise((resolve) => { this.redrawn = resolve })
    try {
      const response = await new FetchRequest("post", this.urlValue, { body, responseKind: "turbo-stream" }).perform()
      if (response.ok) await redrawn
    } catch (error) {
      console.error(error)
    }
    this.saveTargets.forEach((button) => { button.disabled = false })
  }

  formTargetConnected() {
    this.redrawn?.()
  }

  get pending() {
    return this.hasFormTarget && this.formTarget.dataset.pending === "true"
  }

  // The X and Escape. With a family's form open on top, Escape is for that.
  confirmClose(event) {
    if (!this.pending || !event.target.contains(this.element)) return
    if (document.querySelector("#modal_2 [role=dialog], #modal_2 .modal-dialog") || !confirm(this.leaveValue)) event.preventDefault()
  }

  confirmLeave(event) {
    if (this.pending && !confirm(this.leaveValue)) event.preventDefault()
  }

  warnUnload(event) {
    if (this.pending) event.preventDefault()
  }
}
