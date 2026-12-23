import { Controller } from "@hotwired/stimulus"

export default class extends Controller {
  static values = { places: Array }

  async connect() {
    const { Map } = await google.maps.importLibrary("maps")
    const { AdvancedMarkerElement } = await google.maps.importLibrary("marker")

    this.map = new Map(this.element, {
      center: { lat: 35.681236, lng: 139.767125 },
      zoom: 10,
      mapId: "DEMO_MAP_ID",
    })

    this.placesValue.forEach((place) => {
      new AdvancedMarkerElement({
        map: this.map,
        position: { lat: place.latitude, lng: place.longitude },
        title: place.name,
      })
    })
  }
}