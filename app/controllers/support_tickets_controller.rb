class SupportTicketsController < ApplicationController
  before_action :authenticate_user!
  before_action :set_return_context

  def new
    @ticket = SupportTicket.new(
      reported_by: current_user,
      inventory: @inventory,
      link: @return_url
    )
    @upload_configured = OnedriveUploader.configured?
  end

  def create
    @ticket = SupportTicket.new(
      ticket_params.merge(
        reported_by: current_user,
        inventory: @inventory,
        link: @return_url,
        admin_emails: admin_emails
      )
    )

    unless @ticket.valid?
      @upload_configured = OnedriveUploader.configured?
      render :new, status: :unprocessable_content
      return
    end

    OnedriveUploader.new.upload(
      filename: @ticket.filename,
      content: JSON.pretty_generate(@ticket.as_json)
    )
    redirect_to @return_path, notice: t("support.created")
  rescue OnedriveUploader::Error => error
    Rails.logger.error("Support ticket upload failed: #{error.class}: #{error.message}")
    @upload_configured = OnedriveUploader.configured?
    flash.now[:alert] = t("support.upload_failed")
    render :new, status: :service_unavailable
  end

  private

  def set_return_context
    @return_url = normalize_return_url(params[:return_to].presence || request.referer)
    @return_path = URI.parse(@return_url).request_uri
    @inventory = inventory_from_path(@return_path)
  rescue URI::InvalidURIError
    @return_url = root_url
    @return_path = root_path
    @inventory = nil
  end

  def normalize_return_url(raw)
    return root_url if raw.blank?

    uri = URI.parse(raw.to_s)
    return root_url unless uri.is_a?(URI::HTTP)
    return root_url unless uri.host == request.host &&
                           uri.port == request.port &&
                           uri.scheme == request.scheme

    "#{request.base_url}#{uri.request_uri}"
  rescue URI::InvalidURIError
    root_url
  end

  def inventory_from_path(path)
    match = path.to_s.match(%r{\A/inventories/(\d+)(?:/|\z)})
    Inventory.find_by(id: match[1]) if match
  end

  def ticket_params
    params.fetch(:support_ticket, {}).permit(:summary, :priority)
  end

  def admin_emails
    emails = User.where(admin: true).order(:email).pluck(:email)
    fallback = ENV.fetch("SUPPORT_ADMIN_EMAILS", "").split(",").map(&:strip).reject(&:blank?)
    (emails + fallback).uniq
  end
end
