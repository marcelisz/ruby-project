class ApiTokensController < ApplicationController
  before_action :authenticate_user!
  before_action :load_inventory
  before_action :require_inventory_manager!

  def create
    token = @inventory.regenerate_api_token!
    session[:generated_api_token] = token
    redirect_to edit_inventory_path(@inventory), notice: t("flash.api_token_generated")
  end

  private

  def load_inventory
    @inventory = Inventory.find(params[:id])
  end
end
