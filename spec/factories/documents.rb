FactoryBot.define do
  factory :document do
    documentable factory: :unit
    title { "Troop Handbook" }
    file { {io: StringIO.new(title), filename: "handbook.txt", content_type: "text/plain"} }
  end
end
