class Place < ApplicationRecord
  validates :name, presence: true
  validates :address, presence: true
  validate :geocode_address

  private

  def geocode_address
    return if address.blank?

    result = GeocodingClient.call(address)
    if result
      self.latitude = result[:lat]
      self.longitude = result[:lng]
    else
      errors.add(:address, "が見つかりませんでした")
    end
  end
end
