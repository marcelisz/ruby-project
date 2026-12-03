require "cgi"
require "json"
require "net/http"
require "uri"

class OnedriveUploader
  class Error < StandardError; end
  class ConfigurationError < Error; end
  class UploadError < Error; end

  REQUIRED_ENV = %w[
    ONEDRIVE_TENANT_ID
    ONEDRIVE_CLIENT_ID
    ONEDRIVE_CLIENT_SECRET
    ONEDRIVE_DRIVE_ID
  ].freeze

  def self.configured?
    REQUIRED_ENV.all? { |key| ENV[key].present? }
  end

  def upload(filename:, content:)
    raise ConfigurationError, "OneDrive is not configured." unless self.class.configured?

    token = access_token
    uri = upload_uri(filename)
    request = Net::HTTP::Put.new(uri)
    request["Authorization"] = "Bearer #{token}"
    request["Content-Type"] = "application/json"
    request.body = content

    response = perform(uri, request)
    return response if response.is_a?(Net::HTTPSuccess)

    raise UploadError, "OneDrive upload failed (HTTP #{response.code}): #{safe_error(response)}"
  end

  private

  def access_token
    uri = URI.parse(
      "https://login.microsoftonline.com/#{ENV.fetch('ONEDRIVE_TENANT_ID')}/oauth2/v2.0/token"
    )
    request = Net::HTTP::Post.new(uri)
    request.set_form_data(
      "client_id" => ENV.fetch("ONEDRIVE_CLIENT_ID"),
      "client_secret" => ENV.fetch("ONEDRIVE_CLIENT_SECRET"),
      "scope" => "https://graph.microsoft.com/.default",
      "grant_type" => "client_credentials"
    )

    response = perform(uri, request)
    unless response.is_a?(Net::HTTPSuccess)
      raise UploadError, "Microsoft identity request failed (HTTP #{response.code}): #{safe_error(response)}"
    end

    token = JSON.parse(response.body)["access_token"]
    raise UploadError, "Microsoft identity response did not contain an access token." if token.blank?

    token
  rescue JSON::ParserError, TypeError
    raise UploadError, "Microsoft identity response was not valid JSON."
  end

  def upload_uri(filename)
    folder = ENV.fetch("ONEDRIVE_FOLDER", "SupportTickets").to_s.split("/").reject(&:blank?)
    item_path = (folder + [filename]).map { |segment| escape_path(segment) }.join("/")
    drive_id = escape_path(ENV.fetch("ONEDRIVE_DRIVE_ID"))
    URI.parse("https://graph.microsoft.com/v1.0/drives/#{drive_id}/root:/#{item_path}:/content")
  end

  def perform(uri, request)
    http = Net::HTTP.new(uri.host, uri.port)
    http.use_ssl = uri.scheme == "https"
    http.open_timeout = 10
    http.read_timeout = 30
    http.request(request)
  rescue Timeout::Error, SocketError, SystemCallError, OpenSSL::SSL::SSLError => error
    raise UploadError, "OneDrive request failed: #{error.class}"
  end

  def escape_path(value)
    CGI.escape(value.to_s).gsub("+", "%20")
  end

  def safe_error(response)
    body = JSON.parse(response.body)
    error = body["error"]
    message = error.is_a?(Hash) ? error["message"] : error
    message.presence || response.body.to_s.truncate(500)
  rescue JSON::ParserError, TypeError
    response.body.to_s.truncate(500)
  end
end
