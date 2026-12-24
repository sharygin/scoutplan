import { Controller } from "@hotwired/stimulus"
import { FetchRequest } from "@rails/request.js"

// Packing lists on the event form (#32). Which ones the event uses is in the menu's checkboxes and
// saved with the event. The lists themselves are saved right away, from the dialog, as they belong
// to the unit; the server answers with the list's new chip and menu row.
export default class extends Controller {
  static targets = ["chips", "options", "adder", "dialog", "title", "name", "items", "shared", "error", "copy"]
  static values = { url: String, eventId: String, labels: Object }

  // rendered hidden for clients without script; a closed <dialog> stays out of sight on its own
  dialogTargetConnected(dialog) {
    dialog.hidden = false
  }

  toggle({ currentTarget }) {
    this.chip(currentTarget.value).classList.toggle("hidden", !currentTarget.checked)
  }

  remove({ currentTarget }) {
    this.deselect(currentTarget.closest("[data-packing-list-id]").dataset.packingListId)
  }

  add() {
    this.adderTarget.open = false
    this.open(null, this.labelsValue.new)
  }

  edit({ currentTarget }) {
    this.open(currentTarget.closest("[data-packing-list-id]"), this.labelsValue.edit)
  }

  open(chip, title) {
    this.editing = chip?.dataset.packingListId
    this.titleTarget.textContent = title
    this.nameTarget.value = chip?.dataset.name || ""
    this.itemsTarget.value = chip?.dataset.items || ""
    this.sharedTarget.textContent = chip?.dataset.shared || ""
    this.sharedTarget.hidden = !chip?.dataset.shared
    this.copyTarget.hidden = !chip
    this.showError("")
    this.dialogTarget.showModal()
    this.nameTarget.focus()
  }

  cancel() {
    this.dialogTarget.close()
  }

  save() {
    return this.send(this.editing)
  }

  // for a change that only this event needs: the new list takes the other's place here
  async saveAsNew() {
    const original = this.editing
    if (await this.send(null)) this.deselect(original)
  }

  async send(id) {
    if (this.sending) return false

    this.sending = true
    try {
      const request = new FetchRequest(id ? "patch" : "post", id ? `${this.urlValue}/${id}` : this.urlValue, {
        responseKind: "json",
        body: JSON.stringify({
          packing_list: { name: this.nameTarget.value, items_text: this.itemsTarget.value },
          event_id: this.eventIdValue
        })
      })
      const response = await request.perform()
      const body = await response.json
      if (!response.ok) {
        this.showError(body.error || this.labelsValue.failed)
        return false
      }

      this.place(this.chipsTarget, id, body.chip)
      this.place(this.optionsTarget, id, body.option)
      this.dialogTarget.close()
      return true
    } catch {
      this.showError(this.labelsValue.failed)
      return false
    } finally {
      this.sending = false
    }
  }

  place(list, id, html) {
    const existing = id && this.row(list, id)
    if (existing) existing.outerHTML = html
    else list.insertAdjacentHTML("beforeend", html)
  }

  deselect(id) {
    this.chip(id).classList.add("hidden")
    this.row(this.optionsTarget, id).querySelector("input").checked = false
  }

  showError(message) {
    this.errorTarget.textContent = message
    this.errorTarget.classList.toggle("hidden", !message)
  }

  chip(id) {
    return this.row(this.chipsTarget, id)
  }

  row(list, id) {
    return list.querySelector(`[data-packing-list-id="${id}"]`)
  }

  // Enter in the search field would otherwise save the event
  ignore() {}
}
