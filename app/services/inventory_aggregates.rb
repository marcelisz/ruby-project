class InventoryAggregates
  def initialize(inventory)
    @inventory = inventory
  end

  def as_json
    item_data = @inventory.items.pluck(:field_values, :likes_count)
    fields = @inventory.inventory_fields.to_a
    statistics = FieldValuePresenter.new.statistics(fields, item_data.map(&:first))

    {
      inventory: {
        id: @inventory.id,
        title: @inventory.title
      },
      items_count: item_data.size,
      likes_count: item_data.sum { |_, likes_count| likes_count.to_i },
      fields: statistics.map { |field, field_statistics| field_payload(field, field_statistics) },
      generated_at: Time.current.iso8601
    }
  end

  private

  def field_payload(field, statistics)
    {
      id: field.id,
      title: field.title,
      field_type: field.field_type,
      statistics: json_statistics(statistics)
    }
  end

  def json_statistics(statistics)
    statistics.transform_values do |value|
      value.is_a?(BigDecimal) ? value.to_f : value
    end
  end
end
