import { Controller } from "@hotwired/stimulus"
import "spark-md5"

const CHUNK = 4 * 1024 * 1024
const ICONS = {
  "file-pdf": ["pdf"],
  "file-word": ["doc", "docx", "odt", "pages", "rtf"],
  "file-excel": ["xls", "xlsx", "ods", "numbers", "csv"],
  "file-powerpoint": ["ppt", "pptx", "odp", "key"],
  "file-image": ["jpg", "jpeg", "png", "gif", "webp", "heic", "svg", "tif", "tiff"],
  "file-video": ["mov", "mp4", "avi", "mkv", "webm"],
  "file-audio": ["mp3", "m4a", "wav"],
  "file-zipper": ["zip"]
}

// The document library's upload window. Each chosen file gets a card with its own title and settings,
// or one that says why it can't be uploaded. They're checked here first, and again as they arrive.
export default class extends Controller {
  static targets = ["input", "list", "chooser", "chooseLabel", "hint", "uploadButton", "cardTemplate", "problemTemplate"]
  static values = { url: String, duplicatesUrl: String, libraryUrl: String, sizeLimit: Number, titleLength: Number, texts: Object }

  // What's chosen: {file, checksum, checking, problem, copyOf, element}
  entries = []
  number = 0
  uploaded = 0
  uploading = false

  connect() {
    this.refresh()
  }

  disconnect() {
    this.request?.abort()
  }

  browse() {
    this.inputTarget.click()
  }

  async choose() {
    const added = Array.from(this.inputTarget.files).map((file) => {
      return { file, problem: file.size > this.sizeLimitValue ? this.textsValue.too_large : null, checking: true }
    })
    this.inputTarget.value = ""
    this.entries.push(...added)
    added.forEach((entry) => this.draw(entry))
    this.refresh()

    const fits = added.filter((entry) => !entry.problem)
    for (const entry of fits) { entry.checksum = await this.checksum(entry.file) }
    const duplicates = await this.duplicates(fits.map((entry) => entry.checksum))
    added.forEach((entry) => {
      entry.checking = false
      if (!entry.problem) entry.problem = duplicates[entry.checksum] || null
      if (entry.problem && this.entries.includes(entry)) this.draw(entry)
    })
    this.findCopies()
    this.refresh()
  }

  // MD5, as Active Storage keeps it. Null if the file can't be read, which uploading it will tell.
  async checksum(file) {
    try {
      const md5 = new window.SparkMD5.ArrayBuffer()
      for (let start = 0; start < file.size; start += CHUNK) {
        md5.append(await file.slice(start, start + CHUNK).arrayBuffer())
      }
      return btoa(md5.end(true))
    } catch {
      return null
    }
  }

  async duplicates(checksums) {
    const known = checksums.filter(Boolean)
    if (known.length === 0) return {}

    try {
      const response = await fetch(this.duplicatesUrlValue, {
        method: "POST",
        headers: { "Content-Type": "application/json", "Accept": "application/json", "X-CSRF-Token": this.token },
        body: JSON.stringify({ checksums: known })
      })
      return response.ok ? await response.json() : {}
    } catch {
      return {}
    }
  }

  // The same file chosen twice: the later one can't be uploaded while the first is here
  findCopies() {
    const first = new Map()
    this.entries.forEach((entry) => {
      if (!entry.checksum || (entry.problem && !entry.copyOf)) return

      const original = first.get(entry.checksum)
      if (original === entry.copyOf) return first.set(entry.checksum, original || entry)
      entry.copyOf = original
      entry.problem = original ? this.textsValue.chosen_twice.replace("%{title}", () => this.baseName(original.file)) : null
      if (!original) first.set(entry.checksum, entry)
      this.draw(entry)
    })
  }

  // Makes or replaces an entry's card
  draw(entry) {
    const template = entry.problem ? this.problemTemplateTarget : this.cardTemplateTarget
    const holder = document.createElement("template")
    this.number += 1
    holder.innerHTML = template.innerHTML.replaceAll("__CARD__", this.number)
    const card = holder.content.querySelector("[data-card]")
    card.dataset.number = this.number

    const { name, size } = entry.file
    const extension = name.split(".").pop().toLowerCase()
    const icon = Object.keys(ICONS).find((key) => ICONS[key].includes(extension)) || "file"
    card.querySelector("[data-icon]").className = `fa-solid fa-${icon} fa-fw text-stone-400 text-lg ${entry.problem ? "" : "mt-1.5"}`
    card.querySelector("[data-file]").textContent = `${name} · ${this.humanSize(size)}`
    card.querySelector("[data-remove]").setAttribute("aria-label", this.textsValue.remove.replace("%{name}", () => name))
    if (entry.problem) {
      card.querySelector("[data-problem]").textContent = entry.problem
    } else {
      card.querySelector("[data-title-field]").value = this.baseName(entry.file)
    }

    if (entry.element) {
      entry.element.replaceWith(card)
    } else {
      this.listTarget.append(card)
    }
    entry.element = card
  }

  remove({ currentTarget }) {
    const card = currentTarget.closest("[data-card]")
    this.entries = this.entries.filter((entry) => entry.element !== card)
    card.remove()
    this.findCopies()
    this.refresh()
  }

  // Titles' warnings, and what can be done now
  refresh() {
    const ready = this.ready
    let blocked = this.entries.length !== ready.length
    ready.forEach((entry) => {
      const title = this.title(entry)
      const problem = title === "" ? this.textsValue.no_title : (title.length > this.titleLengthValue ? this.textsValue.long_title : "")
      if (problem || !entry.failure) entry.element.querySelector("[data-problem]").textContent = problem
      entry.element.querySelector("[data-status]").textContent = entry.checking ? this.textsValue.checking : ""
      entry.element.querySelector("[data-use-for-all]").classList.toggle("hidden", ready.length < 2 || entry !== ready[0])
      blocked ||= problem !== "" || entry.checking
    })

    const any = this.entries.length > 0
    this.chooseLabelTarget.textContent = any ? this.textsValue.add_more : this.textsValue.choose
    this.chooserTarget.classList.toggle("hidden", this.uploading)
    this.chooserTarget.classList.toggle("py-4", !any)
    this.chooserTarget.classList.toggle("text-center", !any)
    this.hintTarget.classList.toggle("hidden", ready.length === 0 || this.uploading)
    this.uploadButtonTarget.classList.toggle("hidden", !any)
    this.uploadButtonTarget.disabled = blocked || this.uploading
  }

  // Copies the first file's visibility, expiration and tags to the others
  useForAll({ currentTarget }) {
    const [first, ...others] = this.ready.map((entry) => entry.element)
    others.forEach((card) => {
      ["[data-adults-only]", "[data-expires-on]"].forEach((field) => {
        const from = first.querySelector(field)
        if (!from) return
        card.querySelector(field).checked = from.checked
        card.querySelector(field).value = from.value
      })
      this.offerNewTags(card)
      this.tagBoxes(card).forEach((box) => {
        const from = this.tagBoxes(first).find((other) => other.value === box.value)
        box.checked = !!from?.checked
        this.tagLabel(card, box.dataset.value)?.classList?.toggle("hidden", !box.checked)
      })
    })

    const label = currentTarget.textContent
    currentTarget.textContent = this.textsValue.used_for_all
    currentTarget.disabled = true
    setTimeout(() => {
      currentTarget.textContent = label
      currentTarget.disabled = false
    }, 2000)
  }

  // A tag made for one file can be picked for the others
  pickerOpened({ target }) {
    const card = target.closest("[data-card]")
    if (card) this.offerNewTags(card)
  }

  offerNewTags(card) {
    this.ready.map((entry) => entry.element).filter((other) => other !== card).forEach((other) => {
      const known = this.tagBoxes(card).map((box) => box.value)
      this.tagBoxes(other).filter((box) => !known.includes(box.value)).forEach((box) => {
        const option = box.closest("li").cloneNode(true)
        const copy = option.querySelector("input[type=checkbox]")
        copy.checked = false
        copy.id = `document_tag_${box.dataset.value}_${card.dataset.number}`
        card.querySelector("ul[id^=tag_list]").append(option)

        const label = this.tagLabel(other, box.dataset.value).cloneNode(true)
        label.id = `tag_label_${box.dataset.value}_${card.dataset.number}`
        label.classList.add("hidden")
        card.querySelector("details").before(label)
      })
    })
  }

  tagBoxes(card) {
    return Array.from(card.querySelectorAll("ul[id^=tag_list] input[type=checkbox]"))
  }

  tagLabel(card, value) {
    return Array.from(card.querySelectorAll(".rail-chip")).find((label) => label.dataset.value === value)
  }

  // One at a time, so that each is a request of its own size. Any that fail stay, to try again.
  async upload() {
    const queue = this.ready
    this.uploading = true
    // Locked while they wait, once their values have been read: a locked form has none
    queue.forEach((entry) => {
      entry.body = new FormData(entry.element.querySelector("form"))
      this.lock(entry, true)
    })
    for (const [index, entry] of queue.entries()) {
      this.uploadButtonTarget.textContent = this.textsValue.uploading.replace("%{number}", index + 1).replace("%{count}", queue.length)
      this.refresh()
      const failure = await this.send(entry)
      if (!this.element.isConnected) return

      entry.failure = failure
      if (failure) {
        entry.element.querySelector("[data-problem]").textContent = failure
      } else {
        this.uploaded += 1
        this.entries = this.entries.filter((other) => other !== entry)
        entry.element.remove()
      }
    }
    this.uploading = false
    this.ready.forEach((entry) => this.lock(entry, false))
    this.uploadButtonTarget.textContent = this.uploadButtonTarget.dataset.label
    if (this.entries.length === 0) return this.showLibrary()

    this.refresh()
  }

  // Resolves to what went wrong, or null
  send(entry) {
    const card = entry.element
    const body = entry.body
    body.append("document[file]", entry.file)
    body.append("uploaded", this.uploaded)
    this.busy(card, true)

    return new Promise((resolve) => {
      const request = this.request = new XMLHttpRequest()
      request.upload.addEventListener("progress", ({ loaded, total }) => this.progress(card, Math.floor(100 * loaded / total)))
      request.addEventListener("loadend", () => {
        this.busy(card, false)
        if (request.status === 201) return resolve(null)

        let error
        try { error = JSON.parse(request.responseText).error } catch { /* not from the library */ }
        resolve(error || this.textsValue.failed)
      })
      request.open("POST", this.urlValue)
      request.setRequestHeader("Accept", "application/json")
      request.setRequestHeader("X-CSRF-Token", this.token)
      request.send(body)
    })
  }

  lock(entry, locked) {
    entry.element.querySelector("fieldset").disabled = locked
  }

  // Beside the file's name
  progress(card, percent) {
    card.querySelector("[data-progress]").setAttribute("aria-valuenow", percent)
    card.querySelector("[data-percent]").textContent = `${percent}%`
  }

  busy(card, busy) {
    this.progress(card, 0)
    // the others are faded while they wait
    card.querySelector("fieldset").toggleAttribute("data-sending", busy)
    card.querySelector("[data-problem]").textContent = ""
    card.querySelector("[data-settings]").classList.toggle("hidden", busy)
    card.querySelector("[data-progress]").classList.toggle("hidden", !busy)
  }

  // Before the window closes
  closing(event) {
    if (this.uploading && !window.confirm(this.textsValue.stop)) return event.preventDefault()

    this.request?.abort()
    if (this.uploaded > 0) this.showLibrary()
  }

  leaving(event) {
    if (this.uploading) event.preventDefault()
  }

  ignore(event) {
    event.preventDefault()
  }

  showLibrary() {
    window.Turbo.visit(this.libraryUrlValue, { action: "replace" })
  }

  get ready() {
    return this.entries.filter((entry) => !entry.problem)
  }

  title(entry) {
    return entry.element.querySelector("[data-title-field]").value.trim().replace(/\s+/g, " ")
  }

  baseName({ name }) {
    return name.replace(/(.)\.[^.]*$/, "$1").trim()
  }

  humanSize(size) {
    if (size < 1024) return `${size} bytes`
    if (size < 1024 * 1024) return `${Math.round(size / 1024)} KB`
    return `${(size / 1024 / 1024).toFixed(1).replace(/\.0$/, "")} MB`
  }

  get token() {
    return document.querySelector("meta[name=csrf-token]")?.content || ""
  }
}
