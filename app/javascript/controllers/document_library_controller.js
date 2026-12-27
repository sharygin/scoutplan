import { Controller } from "@hotwired/stimulus"

// The document library's list: filters by tag, searches titles, shows inactive documents, and ticks
// documents to edit. Everything is already on the page.
export default class extends Controller {
  static targets = ["document", "filter", "query", "inactive", "empty",
                    "checkbox", "selectAll", "selected", "editButton", "editCount", "editNoun"]

  // tag is the one to show: null for every document, "" for those without one
  connect() {
    const pressed = this.filterTargets.find((filter) => filter.getAttribute("aria-pressed") === "true")
    this.tag = pressed ? JSON.parse(pressed.dataset.tag) : null
    this.update()
  }

  // Clicking the filter that's on turns it off
  filter({ currentTarget }) {
    const tag = JSON.parse(currentTarget.dataset.tag)
    this.tag = tag === this.tag ? null : tag
    this.update()
  }

  // Also after a save, which redraws the list in place
  update() {
    const inactive = this.hasInactiveTarget && this.inactiveTarget.checked
    const documents = this.documentTargets.filter((item) => inactive || item.dataset.inactive !== "true")

    this.filterTargets.forEach((filter) => {
      const tag = JSON.parse(filter.dataset.tag)
      const count = documents.filter((item) => this.tagged(item, tag)).length
      filter.querySelector("[data-count]").textContent = count
      filter.closest("li").classList.toggle("hidden", count === 0 && tag !== null)
    })

    // its last document may have been deleted, retagged or hidden as inactive
    if (this.tag !== null && !documents.some((item) => this.tagged(item, this.tag))) this.tag = null
    this.filterTargets.forEach((filter) => {
      filter.setAttribute("aria-pressed", JSON.parse(filter.dataset.tag) === this.tag)
    })

    const query = this.queryTarget.value.trim().toLowerCase()
    const shown = new Set(documents.filter((item) => {
      return this.tagged(item, this.tag) && item.dataset.title.toLowerCase().includes(query)
    }))
    this.documentTargets.forEach((item) => item.classList.toggle("hidden", !shown.has(item)))
    this.emptyTarget.classList.toggle("hidden", shown.size > 0)
    this.count()
  }

  tagged(item, tag) {
    if (tag === null) return true

    const tags = JSON.parse(item.dataset.tags)
    return tag === "" ? tags.length === 0 : tags.includes(tag)
  }

  startEditing() {
    this.clear()
    this.element.classList.add("editing")
  }

  stopEditing() {
    this.clear()
    this.element.classList.remove("editing")
  }

  clear() {
    this.checkboxTargets.forEach((box) => { box.checked = false })
    this.count()
  }

  selectShown() {
    this.shownCheckboxes.forEach((box) => { box.checked = this.selectAllTarget.checked })
    this.count()
  }

  count() {
    const count = this.checkboxTargets.filter((box) => box.checked).length
    this.selectedTarget.textContent = count
    this.editButtonTarget.disabled = count === 0
    this.editCountTarget.textContent = count > 1 ? count : ""
    this.editNounTarget.textContent = count === 1 ? this.editNounTarget.dataset.one : this.editNounTarget.dataset.other

    const shown = this.shownCheckboxes
    const ticked = shown.filter((box) => box.checked).length
    this.selectAllTarget.checked = ticked > 0 && ticked === shown.length
    this.selectAllTarget.indeterminate = ticked > 0 && ticked < shown.length
  }

  get shownCheckboxes() {
    return this.checkboxTargets.filter((box) => !box.closest("li").classList.contains("hidden"))
  }
}
