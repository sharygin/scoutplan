import { Controller } from "@hotwired/stimulus"

// Bulk edit on the Members page: tick members, then edit or delete them together
export default class extends Controller {
  static targets = ["checkbox", "count", "editButton", "dialog", "title", "names",
                    "removeRow", "tags", "tagTemplate", "deleteButton", "deleteLabel"]

  start() {
    this.element.classList.add("bulk-editing")
    this.count()
  }

  cancel() {
    this.clear()
    this.element.classList.remove("bulk-editing")
  }

  clear() {
    this.checkboxTargets.forEach((box) => { box.checked = false })
    this.count()
  }

  // only members the search and the inactive switch leave on screen
  selectShown() {
    this.checkboxTargets.forEach((box) => {
      if (box.closest("li").offsetParent !== null) box.checked = true
    })
    this.count()
  }

  count() {
    const n = this.selected.length
    this.countTarget.textContent = n
    this.editButtonTarget.disabled = n === 0
    this.editButtonTarget.textContent = `Edit ${this.members(n)}`
  }

  open() {
    const selected = this.selected
    if (selected.length === 0) return

    const n = selected.length
    this.titleTarget.textContent = `Edit ${this.members(n)}`
    this.namesTarget.textContent = selected.map((box) => box.dataset.name).join(", ")
    this.deleteLabelTarget.textContent = `Delete ${this.members(n)}…`
    this.deleteButtonTarget.dataset.turboConfirm = `Delete ${this.members(n)}? This can't be undone.`
    this.showTags(selected)
    this.dialogTarget.showModal()
  }

  close() {
    this.dialogTarget.close()
  }

  // the tags the ticked members have, each one tickable for removal
  showTags(selected) {
    const tags = [...new Set(selected.flatMap((box) => JSON.parse(box.dataset.tags || "[]")))].sort()
    this.tagsTarget.replaceChildren(...tags.map((tag) => {
      const chip = this.tagTemplateTarget.content.firstElementChild.cloneNode(true)
      chip.querySelector("input").value = tag
      chip.querySelector("[data-name]").textContent = tag
      return chip
    }))
    this.removeRowTarget.hidden = tags.length === 0
  }

  members(n) {
    return `${n} ${n === 1 ? "member" : "members"}`
  }

  get selected() {
    return this.checkboxTargets.filter((box) => box.checked)
  }
}
