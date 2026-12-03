require "cgi"
require "json"
require "net/http"
require "uri"

class OnedriveUploader
  class Error < StandardError; end
  class ConfigurationError < Error; end
  class UploadError < Error; end

  REQUIRED_ENV = %w[
    ONEDRIVE_CLIENT_ID
    ONEDRIVE_CLIENT_SECRET
    ONEDRIVE_REFRESH_TOKEN
  ].freeze

  DEFAULT_TENANT = "consumers"
  DEFAULT_FOLDER = "SupportTickets"
  SCOPE = "Files.ReadWrite offline_access"

  def self.configured?
    REQUIRED_ENV.all? { |key| ENV[key].present? }
  end

  def upload(filename:, content:)
    raise ConfigurationError, "Personal OneDrive is not configured." unless self.class.configured?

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
    uri = token_uri
    request = Net::HTTP::Post.new(uri)
    request.set_form_data(
      "client_id" => ENV.fetch("ONEDRIVE_CLIENT_ID"),
      "client_secret" => ENV.fetch("ONEDRIVE_CLIENT_SECRET"),
      "grant_type" => "refresh_token",
      "refresh_token" => ENV.fetch("ONEDRIVE_REFRESH_TOKEN"),
      "scope" => SCOPE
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

  def token_uri
    tenant = ENV.fetch("ONEDRIVE_TENANT_ID", DEFAULT_TENANT).presence || DEFAULT_TENANT
    URI.parse("https://login.microsoftonline.com/#{tenant}/oauth2/v2.0/token")
  end

  def upload_uri(filename)
    folder = ENV.fetch("ONEDRIVE_FOLDER", DEFAULT_FOLDER).to_s.split("/").reject(&:blank?)
    item_path = (folder + [filename]).map { |segment| escape_path(segment) }.join("/")
    URI.parse("https://graph.microsoft.com/v1.0/me/drive/root:/#{item_path}:/content")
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
