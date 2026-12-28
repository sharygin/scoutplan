import { Controller } from "@hotwired/stimulus"

// The document library's list: filters by tag, searches titles, shows inactive documents, and ticks
// documents to share or edit. Everything is already on the page.
export default class extends Controller {
  static targets = ["document", "filter", "query", "inactive", "empty",
                    "checkbox", "selectAll", "selected", "editButton", "editCount", "editNoun",
                    "copyButton", "writeButton", "adultsNote"]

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

  // "sharing" or "editing"
  start({ params: { mode } }) {
    this.stop()
    this.element.classList.add("selecting", mode)
    this.count()
  }

  stop() {
    this.element.classList.remove("selecting", "sharing", "editing")
    this.clear()
  }

  get sharing() {
    return this.element.classList.contains("sharing")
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
    const ticked = this.ticked
    const count = ticked.length
    this.selectedTarget.textContent = count

    // Disabled while sharing too, or Enter would open the edit window
    this.editButtonTarget.disabled = count === 0 || this.sharing
    this.editCountTarget.textContent = count > 1 ? count : ""
    this.editNounTarget.textContent = count === 1 ? this.editNounTarget.dataset.one : this.editNounTarget.dataset.other

    this.copyButtonTarget.disabled = count === 0
    this.writeButtonTargets.forEach((button) => { button.disabled = count === 0 })
    const adultsOnly = this.sharing && ticked.some((box) => box.closest("li").dataset.adultsOnly === "true")
    this.adultsNoteTarget.classList.toggle("hidden", !adultsOnly)

    const shown = this.shownCheckboxes
    const shownTicked = shown.filter((box) => box.checked).length
    this.selectAllTarget.checked = shownTicked > 0 && shownTicked === shown.length
    this.selectAllTarget.indeterminate = shownTicked > 0 && shownTicked < shown.length
  }

  // Each title with its link below
  async copy() {
    const links = this.ticked.map((box) => {
      const { title, url } = box.closest("li").dataset
      return `${title}\n${url}`
    })
    await navigator.clipboard.writeText(links.join("\n\n"))

    const button = this.copyButtonTarget
    this.copyLabel ??= button.textContent
    button.textContent = button.dataset.copied
    clearTimeout(this.copyTimeout)
    this.copyTimeout = setTimeout(() => { button.textContent = this.copyLabel }, 2000)
  }

  // Opens the message composer with the ticked documents' links in it
  write() {
    const query = new URLSearchParams(this.ticked.map((box) => ["document_ids[]", box.value]))
    window.Turbo.visit(`${this.writeButtonTarget.dataset.url}?${query}`, { frame: "modal" })
  }

  // That message has been sent or saved. Attaching a file to it is a form of its own, and stays.
  sent({ target, detail }) {
    if (this.sharing && detail.success && target.elements.from_library) this.stop()
  }

  disconnect() {
    clearTimeout(this.copyTimeout)
  }

  get ticked() {
    return this.checkboxTargets.filter((box) => box.checked)
  }

  // Those that can be ticked now: only one's own while editing, unless an admin
  get shownCheckboxes() {
    return this.checkboxTargets.filter((box) => {
      return (this.sharing || box.dataset.editable === "true") && !box.closest("li").classList.contains("hidden")
    })
  }
}
