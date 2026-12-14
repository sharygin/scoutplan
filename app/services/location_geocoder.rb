# frozen_string_literal: true

require "net/http"

# Finds where a place is with Google's Places API (Text Search), using the
# GOOGLE_API_KEY that already draws the event maps. Text Search finds street
# addresses and named places alike ("Silver Falls State Park, OR").
#
#   LocationGeocoder.call("123 Main St, Portland, OR")
#   # => #<struct coordinates=[45.52, -122.67], status="found">
#
# Never raises: a missing key, a refusal from Google or a network failure all
# come back as a result with no coordinates and a status saying why.
class LocationGeocoder
  URL = URI("https://places.googleapis.com/v1/places:searchText")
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
    return Result.new(nil, refusal(response)) unless response.is_a?(Net::HTTPSuccess)

    found(JSON.parse(response.body).dig("places", 0, "location"))
  rescue JSON::ParserError, Timeout::Error, SocketError, SystemCallError, OpenSSL::SSL::SSLError => e
    Result.new(nil, "#{e.class}: #{e.message}")
  end

  private

  def found(location)
    return Result.new(nil, "not found") unless location

    Result.new([location["latitude"], location["longitude"]], "found")
  end

  def request
    Net::HTTP.start(URL.host, URL.port, use_ssl: true, open_timeout: TIMEOUT, read_timeout: TIMEOUT) do |http|
      http.request(build_request)
    end
  end

  def build_request
    Net::HTTP::Post.new(URL).tap do |post|
      post["Content-Type"] = "application/json"
      post["X-Goog-Api-Key"] = @api_key
      post["X-Goog-FieldMask"] = "places.location"
      # a key restricted to the app's website accepts requests that name it
      post["Referer"] = referer if referer
      post.body = { textQuery: @query, pageSize: 1 }.to_json
    end
  end

  def referer
    host = Rails.application.default_url_options[:host]
    return if host.blank?

    protocol = Rails.application.default_url_options[:protocol].presence || "https"
    "#{protocol}://#{host}/"
  end

  # Google explains a refusal in the body, e.g. "Places API (New) has not been used in project ..."
  def refusal(response)
    message = JSON.parse(response.body).dig("error", "message")
    ["HTTP #{response.code}", message].compact.join(": ")
  rescue JSON::ParserError
    "HTTP #{response.code}"
  end
end
