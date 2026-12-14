require "rails_helper"

# Spec de humo: verifica que el entorno de test (Rails + PostgreSQL) esté operativo
RSpec.describe "Setup" do
  it "connects to the database" do
    expect(ActiveRecord::Base.connection.select_value("SELECT 1")).to eq(1)
  end
end
