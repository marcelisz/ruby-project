require "test_helper"

class InventoryApiTest < ActionDispatch::IntegrationTest
  setup do
    @category = Category.create!(name: "API equipment")
    @owner = User.create!(name: "API Owner", email: "api-owner@example.com")
    @writer = User.create!(name: "API Writer", email: "api-writer@example.com")
    @admin = User.create!(name: "API Admin", email: "api-admin@example.com", admin: true)
    @other_owner = User.create!(name: "Other Owner", email: "other-owner@example.com")

    @inventory = Inventory.create!(
      title: "API laptops", description: "Aggregate me", category: @category, creator: @owner
    )
    @inventory.inventory_accesses.create!(user: @writer)
    @model = @inventory.inventory_fields.create!(
      title: "Model", field_type: "single_line_text"
    )
    @price = @inventory.inventory_fields.create!(
      title: "Price", field_type: "number"
    )
    @item = @inventory.items.create!(
      created_by: @owner,
      field_values: { @model.id.to_s => "MacBook Pro", @price.id.to_s => "2499.99" }
    )
    @other_inventory = Inventory.create!(
      title: "Other inventory", category: @category, creator: @other_owner
    )
  end

  test "owner can generate an API token in the settings tab" do
    sign_in @owner

    get edit_inventory_path(@inventory)
    assert_response :success
    assert_select "h2", text: I18n.t("settings.api_title")
    assert_select "form[action=?]", api_token_inventory_path(@inventory)

    post api_token_inventory_path(@inventory)
    assert_redirected_to edit_inventory_path(@inventory)
    follow_redirect!

    assert_response :success
    token = css_select("input#inventory_api_token").first["value"]
    assert_operator token.length, :>=, 40
    assert_equal token, css_select("input#inventory_api_token").first["value"]

    @inventory.reload
    assert @inventory.api_token?
    assert_equal Inventory.digest_api_token(token), @inventory.api_token_digest
    refute_equal token, @inventory.api_token_digest
  end

  test "admin can generate an API token" do
    sign_in @admin

    post api_token_inventory_path(@inventory)

    assert_redirected_to edit_inventory_path(@inventory)
    assert @inventory.reload.api_token?
  end

  test "writers and guests cannot generate API tokens" do
    sign_in @writer
    post api_token_inventory_path(@inventory)
    assert_redirected_to inventory_path(@inventory)
    assert_not @inventory.reload.api_token?

    sign_out @writer
    post api_token_inventory_path(@inventory)
    assert_redirected_to new_user_session_path
  end

  test "valid token returns aggregates only for its inventory" do
    token = generate_token(@inventory)

    get api_v1_inventory_aggregates_path(@inventory),
        headers: { "Authorization" => "Bearer #{token}" }

    assert_response :success
    assert_equal "no-store", response.headers["Cache-Control"]
    payload = JSON.parse(response.body)

    assert_equal @inventory.id, payload.dig("inventory", "id")
    assert_equal "API laptops", payload.dig("inventory", "title")
    assert_equal 1, payload["items_count"]
    assert_equal 0, payload["likes_count"]
    assert payload["generated_at"].present?

    price = payload["fields"].find { |field| field["id"] == @price.id }
    assert_equal "number", price["field_type"]
    assert_equal 1, price.dig("statistics", "count")
    assert_equal 2499.99, price.dig("statistics", "average")

    model = payload["fields"].find { |field| field["id"] == @model.id }
    assert_equal [["MacBook Pro", 1]], model.dig("statistics", "frequent")

    get api_v1_current_inventory_aggregates_path,
        headers: { "Authorization" => "Bearer #{token}" }
    assert_response :success
    assert_equal @inventory.id, JSON.parse(response.body).dig("inventory", "id")
  end

  test "token cannot read another inventory" do
    token = generate_token(@inventory)

    get api_v1_inventory_aggregates_path(@other_inventory),
        headers: { "Authorization" => "Bearer #{token}" }

    assert_response :not_found
    assert_equal "not_found", JSON.parse(response.body)["error"]
  end

  test "missing and invalid tokens return unauthorized" do
    get api_v1_inventory_aggregates_path(@inventory)
    assert_response :unauthorized
    assert_equal "unauthorized", JSON.parse(response.body)["error"]

    get api_v1_inventory_aggregates_path(@inventory),
        headers: { "Authorization" => "Bearer not-a-real-token" }
    assert_response :unauthorized

    get api_v1_inventory_aggregates_path(@inventory),
        headers: { "X-API-Token" => "not-a-real-token" }
    assert_response :unauthorized
  end

  test "X-API-Token is accepted as an alternative header" do
    token = generate_token(@inventory)

    get api_v1_inventory_aggregates_path(@inventory),
        headers: { "X-API-Token" => token }

    assert_response :success
    assert_equal @inventory.id, JSON.parse(response.body).dig("inventory", "id")
  end

  test "regenerating a token invalidates the previous token" do
    first_token = generate_token(@inventory)

    post api_token_inventory_path(@inventory)
    follow_redirect!
    second_token = css_select("input#inventory_api_token").first["value"]

    refute_equal first_token, second_token

    get api_v1_inventory_aggregates_path(@inventory),
        headers: { "Authorization" => "Bearer #{first_token}" }
    assert_response :unauthorized

    get api_v1_inventory_aggregates_path(@inventory),
        headers: { "Authorization" => "Bearer #{second_token}" }
    assert_response :success
  end

  private

  def generate_token(inventory)
    sign_in @owner
    post api_token_inventory_path(inventory)
    follow_redirect!
    css_select("input#inventory_api_token").first["value"]
  end
end
