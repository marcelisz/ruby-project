require "test_helper"

class SupportTicketsTest < ActionDispatch::IntegrationTest
  setup do
    @category = Category.create!(name: "Support equipment")
    @owner = User.create!(name: "Support Owner", email: "support-owner@example.com")
    @admin = User.create!(name: "Support Admin", email: "support-admin@example.com", admin: true)
    @inventory = Inventory.create!(
      title: "Support laptops",
      category: @category,
      creator: @owner
    )
  end

  test "guests cannot open or submit a support ticket" do
    get help_path
    assert_redirected_to new_user_session_path

    post help_path, params: { support_ticket: { summary: "Help", priority: "High" } }
    assert_redirected_to new_user_session_path
  end

  test "signed-in users see the help link in the header" do
    get root_path
    assert_response :success
    assert_select "a[title=?]", I18n.t("header.help"), count: 0

    sign_in @owner
    get root_path
    assert_response :success
    assert_select "a[title=?]", I18n.t("header.help"), count: 1
  end

  test "support form asks for summary and priority" do
    sign_in @owner

    with_configured_uploader do
      get help_path(return_to: inventory_url(@inventory))
    end

    assert_response :success
    assert_select "textarea#support_ticket_summary"
    assert_select "select#support_ticket_priority"
    assert_select "option[value=?]", "High"
    assert_select "option[value=?]", "Average"
    assert_select "option[value=?]", "Low"
    assert_select "input[type=hidden][name=return_to][value=?]", inventory_url(@inventory)
  end

  test "submitting a ticket uploads the expected JSON" do
    sign_in @owner
    uploaded = {}
    uploader = fake_uploader(uploaded)

    with_configured_uploader do
      with_uploader(uploader) do
        post help_path(return_to: inventory_url(@inventory)), params: {
          support_ticket: { summary: "The item editor fails", priority: "High" },
          return_to: inventory_url(@inventory)
        }
      end
    end

    assert_redirected_to inventory_path(@inventory)
    payload = JSON.parse(uploaded.fetch(:content))

    assert_equal "#{@owner.name} <#{@owner.email}>", payload["Reported by"]
    assert_equal @inventory.title, payload["Inventory"]
    assert_equal inventory_url(@inventory), payload["Link"]
    assert_equal "High", payload["Priority"]
    assert_equal "The item editor fails", payload["Summary"]
    assert_equal [@admin.email], payload["Admins"]
    assert_match(/\Asupport-ticket-\d{8}T\d{6}Z-[0-9a-f]{8}\.json\z/, uploaded[:filename])
  end

  test "ticket validation failures do not upload" do
    sign_in @owner
    uploader = Object.new
    uploader.define_singleton_method(:upload) do |filename:, content:|
      raise "should not upload"
    end

    with_configured_uploader do
      with_uploader(uploader) do
        post help_path, params: {
          support_ticket: { summary: "", priority: "Urgent" },
          return_to: inventory_url(@inventory)
        }
      end
    end

    assert_response :unprocessable_content
    assert_select "textarea#support_ticket_summary"
  end

  test "upload failures show an error and keep the form" do
    sign_in @owner
    uploader = Object.new
    uploader.define_singleton_method(:upload) do |filename:, content:|
      raise OnedriveUploader::UploadError, "OneDrive unavailable"
    end

    with_configured_uploader do
      with_uploader(uploader) do
        post help_path(return_to: inventory_url(@inventory)), params: {
          support_ticket: { summary: "Upload fails", priority: "Low" },
          return_to: inventory_url(@inventory)
        }
      end
    end

    assert_response :service_unavailable
    assert_includes response.body, I18n.t("support.upload_failed")
  end

  private

  def with_configured_uploader
    original = OnedriveUploader.method(:configured?)
    OnedriveUploader.define_singleton_method(:configured?) { true }
    yield
  ensure
    OnedriveUploader.singleton_class.send(:remove_method, :configured?)
    OnedriveUploader.define_singleton_method(:configured?, original)
  end

  def with_uploader(uploader)
    original = OnedriveUploader.method(:new)
    OnedriveUploader.define_singleton_method(:new) { |*| uploader }
    yield
  ensure
    OnedriveUploader.singleton_class.send(:remove_method, :new)
    OnedriveUploader.define_singleton_method(:new, original)
  end

  def fake_uploader(store)
    uploader = Object.new
    uploader.define_singleton_method(:upload) do |filename:, content:|
      store[:filename] = filename
      store[:content] = content
    end
    uploader
  end
end
