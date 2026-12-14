# frozen_string_literal: true

require "net/http"

# Finds where a place is with Google's Geocoding API, using the GOOGLE_API_KEY
# that already draws the event maps.
#
#   LocationGeocoder.call("123 Main St, Portland, OR")
#   # => #<struct coordinates=[45.52, -122.67], status="found">
#
# Never raises: a missing key, a refusal from Google or a network failure all
# come back as a result with no coordinates and a status saying why.
class LocationGeocoder
  URL = "https://maps.googleapis.com/maps/api/geocode/json"
  TIMEOUT = 5

  Result = Struct.new(:coordinates, :status) do
    def found?
      coordinates.present?
    end
  end

  def self.call(query, api_key: ENV.fetch("GOOGLE_API_KEY", nil))
    new(query, api_key).call
  end

  def initialize(query, api_key)
    @query = query.to_s.strip
    @api_key = api_key
  end

  def call
    return Result.new(nil, "no GOOGLE_API_KEY") if @api_key.blank?
    return Result.new(nil, "nothing to look up") if @query.blank?

    response = request
    return Result.new(nil, "HTTP #{response.code}") unless response.is_a?(Net::HTTPSuccess)

    answer(JSON.parse(response.body))
  rescue JSON::ParserError, Timeout::Error, SocketError, SystemCallError, OpenSSL::SSL::SSLError => e
    Result.new(nil, "#{e.class}: #{e.message}")
  end

  private

  # Google answers 200 even when it refuses; its status and error_message say why,
  # e.g. REQUEST_DENIED: "This API project is not authorized to use this API."
  def answer(body)
    case body["status"]
    when "OK"
      location = body.dig("results", 0, "geometry", "location")
      Result.new([location["lat"], location["lng"]], "found")
    when "ZERO_RESULTS"
      Result.new(nil, "not found")
    else
      Result.new(nil, [body["status"], body["error_message"]].compact.join(": "))
    end
  end

  def request
    uri = URI(URL)
    uri.query = URI.encode_www_form(address: @query, key: @api_key)
    Net::HTTP.start(uri.host, uri.port, use_ssl: true, open_timeout: TIMEOUT, read_timeout: TIMEOUT) do |http|
      http.request(Net::HTTP::Get.new(uri))
    end
  end
end
