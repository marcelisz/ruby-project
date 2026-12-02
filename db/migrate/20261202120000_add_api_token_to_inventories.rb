class AddApiTokenToInventories < ActiveRecord::Migration[8.1]
  def change
    add_column :inventories, :api_token_digest, :string, limit: 64
    add_column :inventories, :api_token_generated_at, :datetime
    add_index :inventories, :api_token_digest, unique: true
  end
end
