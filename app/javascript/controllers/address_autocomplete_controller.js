import { Controller } from "@hotwired/stimulus"

// Suggests addresses from Google Places (API New) as you type. Picking one fills
// in the address and its coordinates, so the location needs no lookup later.
// Typing over a picked address clears the coordinates again, and the server
// looks them up when the location is saved. Without a key this does nothing,
// and the field is a plain text box.
//
//   div.relative(data-controller="address-autocomplete"
//                data-address-autocomplete-api-key-value="...")
//     input(data-address-autocomplete-target="input" data-action="...")
//     input(type="hidden" data-address-autocomplete-target="latitude")
//     input(type="hidden" data-address-autocomplete-target="longitude")
export default class extends Controller {
  static targets = ["input", "latitude", "longitude"]
  static values = { apiKey: String }

  connect() {
    if (!this.apiKeyValue) { return }

    this.suggestions = []
    this.highlighted = -1
    this.list = this.buildList()
    this.element.appendChild(this.list)
  }

  disconnect() {
    clearTimeout(this.timer)
    this.list?.remove()
  }

  // ---- typing -------------------------------------------------------------

  search() {
    this.clearCoordinates()
    if (!this.apiKeyValue) { return }

    clearTimeout(this.timer)
    const query = this.inputTarget.value.trim()
    if (query.length < 3) { return this.close() }

    this.timer = setTimeout(() => this.fetchSuggestions(query), 250)
  }

  navigate(event) {
    if (!this.isOpen()) { return }

    switch (event.key) {
      case "ArrowDown":
        event.preventDefault()
        this.highlight(Math.min(this.highlighted + 1, this.suggestions.length - 1))
        break
      case "ArrowUp":
        event.preventDefault()
        this.highlight(Math.max(this.highlighted - 1, 0))
        break
      case "Enter":
        if (this.highlighted < 0) { return }
        event.preventDefault() // pick the suggestion rather than submit the form
        this.pick(this.suggestions[this.highlighted])
        break
      case "Escape":
        event.preventDefault()
        this.close()
        break
    }
  }

  // a click on a suggestion blurs the field first, so wait for it
  dismiss() {
    setTimeout(() => this.close(), 150)
  }

  // ---- Google -------------------------------------------------------------

  async fetchSuggestions(query) {
    try {
      const places = await loadPlaces(this.apiKeyValue)
      this.sessionToken ||= new places.AutocompleteSessionToken()
      const { suggestions } = await places.AutocompleteSuggestion.fetchAutocompleteSuggestions({
        input: query,
        sessionToken: this.sessionToken
      })

      // a slower answer to an earlier query must not replace a newer one
      if (query !== this.inputTarget.value.trim()) { return }
      this.show(suggestions.map((suggestion) => suggestion.placePrediction).filter(Boolean))
    } catch (error) {
      console.warn("Address suggestions are unavailable:", error)
      this.close()
    }
  }

  async pick(prediction) {
    this.close()
    try {
      const place = prediction.toPlace()
      await place.fetchFields({ fields: ["formattedAddress", "location"] })

      this.inputTarget.value = place.formattedAddress || prediction.text.toString()
      if (place.location) {
        this.setCoordinates(place.location.lat(), place.location.lng())
      }
    } catch (error) {
      console.warn("Couldn't fetch the picked address:", error)
      this.inputTarget.value = prediction.text.toString()
    }

    // each pick ends Google's billing session; the next search starts a new one
    this.sessionToken = null
    this.inputTarget.dispatchEvent(new Event("change", { bubbles: true }))
  }

  // ---- the list -----------------------------------------------------------

  buildList() {
    const list = document.createElement("ul")
    list.className = "hidden absolute left-0 right-0 z-30 mt-1 py-1 bg-white border border-paper-400 rounded-lg drop-shadow-overhead text-sm max-h-64 overflow-y-auto"
    list.setAttribute("role", "listbox")
    return list
  }

  show(predictions) {
    this.suggestions = predictions
    this.highlighted = -1
    this.list.replaceChildren(...predictions.map((prediction, index) => this.buildItem(prediction, index)))
    this.list.classList.toggle("hidden", predictions.length === 0)
  }

  buildItem(prediction, index) {
    const item = document.createElement("li")
    item.setAttribute("role", "option")
    item.className = "px-3 py-2 cursor-pointer hover:bg-paper-100"

    const main = document.createElement("div")
    main.className = "font-medium"
    main.textContent = prediction.mainText?.toString() || prediction.text.toString()
    item.appendChild(main)

    const secondary = prediction.secondaryText?.toString()
    if (secondary) {
      const detail = document.createElement("div")
      detail.className = "text-xs text-paper-600"
      detail.textContent = secondary
      item.appendChild(detail)
    }

    item.addEventListener("mousedown", (event) => event.preventDefault()) // keep focus in the field
    item.addEventListener("click", () => this.pick(prediction))
    item.addEventListener("mouseenter", () => this.highlight(index))
    return item
  }

  highlight(index) {
    this.highlighted = index
    Array.from(this.list.children).forEach((item, i) => {
      item.classList.toggle("bg-paper-100", i === index)
      item.setAttribute("aria-selected", i === index)
    })
  }

  close() {
    clearTimeout(this.timer)
    this.list?.classList.add("hidden")
    this.highlighted = -1
  }

  isOpen() {
    return this.list && !this.list.classList.contains("hidden")
  }

  // ---- coordinates ----------------------------------------------------------

  setCoordinates(latitude, longitude) {
    if (this.hasLatitudeTarget) { this.latitudeTarget.value = latitude }
    if (this.hasLongitudeTarget) { this.longitudeTarget.value = longitude }
  }

  clearCoordinates() {
    this.setCoordinates("", "")
  }
}

// Loads the Maps JavaScript API once per page, then its Places library.
let mapsReady = null

function loadPlaces(apiKey) {
  if (!window.google?.maps?.importLibrary) {
    mapsReady ||= new Promise((resolve, reject) => {
      const callback = "addressAutocompleteMapsReady"
      window[callback] = () => resolve()

      const script = document.createElement("script")
      script.src = `https://maps.googleapis.com/maps/api/js?key=${encodeURIComponent(apiKey)}&loading=async&callback=${callback}`
      script.async = true
      script.onerror = () => { mapsReady = null; reject(new Error("Google Maps didn't load")) }
      document.head.appendChild(script)
    })
  }

  return (mapsReady || Promise.resolve()).then(() => window.google.maps.importLibrary("places"))
}
