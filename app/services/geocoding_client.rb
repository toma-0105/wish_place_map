require "net/http"

class GeocodingClient
  ENDPOINT = "https://maps.googleapis.com/maps/api/geocode/json"

  def self.call(address)
    uri = URI(ENDPOINT)
    uri.query = URI.encode_www_form(
      address: address,
      key: Rails.application.credentials.dig(:google_maps, :server_key),
      language: "ja"
    )

    res = Net::HTTP.get_response(uri)
    return nil unless res.is_a?(Net::HTTPSuccess)

    json = JSON.parse(res.body)
    return nil unless json["status"] == "OK"

    location = json.dig("results", 0, "geometry", "location")
    { lat: location["lat"], lng: location["lng"] }
  end
end
