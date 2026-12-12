# frozen_string_literal: true

# Creates (or updates) a password-login admin and their unit, so a new instance can be used before
# outbound email works. Run by the `create-admin` command of .github/workflows/selfhost-deploy.yml:
#
#   bin/rails runner config/selfhost/create_admin.rb <base64 of a JSON object>
#
# The JSON has email, password, first_name, last_name, unit_name, unit_location. It arrives
# base64-encoded so names with spaces survive the trip through Kamal and SSH unchanged.
require "base64"
require "json"

params = JSON.parse(Base64.strict_decode64(ARGV.fetch(0)))
missing = %w[email password first_name last_name unit_name unit_location].select { |k| params[k].to_s.strip.empty? }
abort "create_admin: missing #{missing.join(", ")}" if missing.any?

user = User.find_or_initialize_by(email: params["email"].strip.downcase)
user.assign_attributes(first_name: params["first_name"], last_name: params["last_name"], password: params["password"])
user.save!
puts "User #{user.email}: #{user.previously_new_record? ? "created" : "updated, password reset"}"

# New units copy their event categories from the shared defaults (EventCategory.seeds). A fresh
# database has none, since db:prepare doesn't load db/seeds/, so load them first.
if EventCategory.seeds.none?
  load Rails.root.join("db/seeds/event_categories.seeds.rb").to_s
  puts "Loaded #{EventCategory.seeds.count} default event categories"
end

unit = user.units.find_by(name: params["unit_name"])
if unit
  puts "Unit #{unit.name} already exists (slug #{unit.slug}); left as is"
else
  unit = NewUnitService.new(user).create(params["unit_name"], params["unit_location"])
  abort "create_admin: couldn't create the unit (is the name/location already taken?)" unless unit
  puts "Unit #{unit.name} created (slug #{unit.slug}), #{user.email} is its admin"
end

# The unit's mail is sent from "<unit name>" <slug@EMAIL_DOMAIN> (Unit#from_address). The slug
# isn't shown or editable in the app, so set it here: the workflow passes MAIL_FROM's local part.
slug = params["unit_slug"].to_s.strip.downcase
if slug.present? && unit.slug != slug
  if Unit.where(slug: slug).where.not(id: unit.id).exists?
    warn "create_admin: another unit already uses #{slug}@; #{unit.name} keeps #{unit.slug}@"
  else
    unit.update!(slug: slug)
    puts "Unit #{unit.name} now sends from #{unit.from_address}"
  end
end

# List every feature switch upstream's code checks in /flipper, switched off, so they can be
# enabled from there. Flipper.add creates a switch without enabling it, and leaves an existing one
# (and its setting) alone. Add new switches here as features need them.
FEATURE_SWITCHES = %i[
  deliver_email ai_event_parsing chat digest email_invitations event_brief headcount_limit
  inbox integrations messages payments planner timezone_diagnostics
].freeze
added = FEATURE_SWITCHES.reject { |name| Flipper.exist?(name) }
added.each { |name| Flipper.add(name) }
puts "Feature switches: #{added.any? ? "added #{added.join(", ")} (off)" : "all present"}; " \
     "enabled: #{FEATURE_SWITCHES.select { |name| Flipper.enabled?(name) }.join(", ").presence || "none fully"}"
