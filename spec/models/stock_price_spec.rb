require "rails_helper"

RSpec.describe StockPrice, type: :model do
  describe "associations" do
    it { is_expected.to belong_to(:stock) }
  end

  describe "validations" do
    it { is_expected.to validate_presence_of(:price) }
    it { is_expected.to validate_numericality_of(:price).is_greater_than(0) }
  end

  describe "recorded_at default" do
    it "defaults to the current time when not provided" do
      freeze_time do
        price = create(:stock_price, recorded_at: nil)

        expect(price.recorded_at).to eq(Time.current)
      end
    end

    it "keeps an explicit recorded_at" do
      moment = 3.days.ago.change(usec: 0)

      expect(create(:stock_price, recorded_at: moment).recorded_at).to eq(moment)
    end
  end
end
