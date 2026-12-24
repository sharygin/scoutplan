import { Controller } from "@hotwired/stimulus"
import { FetchRequest } from "@rails/request.js"

// Dragging a name to another list on the event dashboard changes that person's RSVP. The server
// answers with the whole dashboard redrawn, so nothing is moved here.
const RESPONSES = { rsvps_accepted_column: "accepted", rsvps_declined_column: "declined" }

export default class extends Controller {
  static values = { unitId: String, eventId: String }

  dragstart(event) {
    this.item = event.target.closest(".member-item")
    this.origin = this.item.closest(".member-column")
    event.dataTransfer.effectAllowed = "move"
    event.dataTransfer.setData("text/plain", this.item.id) // Firefox needs some data to drag
    this.element.classList.add(`dragging-from-${this.kind(this.origin)}`)
  }

  dragend() {
    this.element.classList.remove("dragging-from-members", "dragging-from-accepted", "dragging-from-declined")
    this.highlight(null)
    this.item = this.origin = null
  }

  dragover(event) {
    const column = this.dropColumn(event)
    this.highlight(column)
    if (column) event.preventDefault() // allows the drop
  }

  dragleave(event) {
    if (!this.element.contains(event.relatedTarget)) this.highlight(null)
  }

  drop(event) {
    const column = this.dropColumn(event)
    if (!column) return

    event.preventDefault()
    const response = RESPONSES[column.id] || "delete"
    const { rsvpId, memberId } = this.item.dataset
    if (rsvpId) {
      this.send("patch", `${this.path}/${rsvpId}`, { response })
    } else {
      this.send("post", this.path, { response, unit_membership_id: memberId })
    }
  }

  // The list under the pointer, if dropping there would change anything. No Response and Family &
  // Friends count as one: which of them someone returns to depends on their membership.
  dropColumn(event) {
    const column = event.target.closest(".member-column")
    if (!column || !this.item || this.kind(column) === this.kind(this.origin)) return null
    return column
  }

  kind(column) {
    return column.id.startsWith("members") ? "members" : column.id.split("_")[1]
  }

  highlight(target) {
    const group = target?.dataset.dropGroup
    this.element.querySelectorAll(".member-column").forEach((column) => {
      column.classList.toggle("droptarget", column === target || (!!group && column.dataset.dropGroup === group))
    })
  }

  send(method, url, fields) {
    const body = new FormData()
    Object.entries(fields).forEach(([name, value]) => body.append(`event_rsvp[${name}]`, value))
    return new FetchRequest(method, url, { body, responseKind: "turbo-stream" }).perform()
  }

  get path() {
    return `/u/${this.unitIdValue}/schedule/${this.eventIdValue}/event_rsvps`
  }
}
