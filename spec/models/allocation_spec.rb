require "rails_helper"

RSpec.describe Allocation, type: :model do
  describe "associations" do
    it { is_expected.to belong_to(:portfolio) }
    it { is_expected.to belong_to(:stock) }
  end

  describe "validations" do
    subject { build(:allocation) }

    it { is_expected.to validate_presence_of(:weight) }
    it { is_expected.to validate_numericality_of(:weight).is_greater_than(0).is_less_than_or_equal_to(1) }
    it { is_expected.to validate_uniqueness_of(:stock_id).scoped_to(:portfolio_id) }
  end
end
