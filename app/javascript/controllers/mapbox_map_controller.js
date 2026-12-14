import { Controller } from "@hotwired/stimulus"

// An interactive Mapbox map with a pin, drawn into this element. Rendered by
// LocationsHelper#mapbox_map_tag when MAPBOX_TOKEN is set. Mapbox GL is loaded
// from Mapbox's CDN the first time a map appears.
export default class extends Controller {
  static values = { token: String, latitude: Number, longitude: Number, zoom: { type: Number, default: 10 } }

  async connect() {
    try {
      const mapboxgl = await loadMapboxGl()
      if (!this.element.isConnected) { return }

      const center = [this.longitudeValue, this.latitudeValue]
      this.map = new mapboxgl.Map({
        container: this.element,
        accessToken: this.tokenValue,
        style: "mapbox://styles/mapbox/streets-v12",
        center: center,
        zoom: this.zoomValue,
        cooperativeGestures: true // scrolling the page doesn't zoom the map
      })
      this.map.addControl(new mapboxgl.NavigationControl({ showCompass: false }))
      new mapboxgl.Marker({ color: "#e11d48" }).setLngLat(center).addTo(this.map)
    } catch (error) {
      console.warn("The map couldn't be drawn:", error)
    }
  }

  disconnect() {
    this.map?.remove()
    this.map = null
  }
}

const MAPBOX_GL = "https://api.mapbox.com/mapbox-gl-js/v3.5.1/mapbox-gl"
let mapboxReady = null

function loadMapboxGl() {
  if (window.mapboxgl) { return Promise.resolve(window.mapboxgl) }

  mapboxReady ||= new Promise((resolve, reject) => {
    const stylesheet = document.createElement("link")
    stylesheet.rel = "stylesheet"
    stylesheet.href = `${MAPBOX_GL}.css`
    document.head.appendChild(stylesheet)

    const script = document.createElement("script")
    script.src = `${MAPBOX_GL}.js`
    script.onload = () => resolve(window.mapboxgl)
    script.onerror = () => { mapboxReady = null; reject(new Error("Mapbox GL didn't load")) }
    document.head.appendChild(script)
  })
  return mapboxReady
}
