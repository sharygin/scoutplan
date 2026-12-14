# frozen_string_literal: true

# Self-hosting: one line per feature switch on /flipper, saying what it turns on, so a switch
# isn't flipped blind. Add a line when a new switch appears; one without a line shows none.
SELFHOST_FLIPPER_DESCRIPTIONS = {
  ai_event_parsing: "AI reads inbound event emails (needs Mailgun and OpenAI, not set up).",
  chat: "A discussion thread on each event page.",
  deliver_email: "Master switch: no email leaves the site while this is off.",
  digest: "Weekly newsletter email to members.",
  email_invitations: "\"Email me a calendar invite\" in an event's menu.",
  event_brief: "\"Download brief\" (printable PDF) in an event's menu.",
  headcount_limit: "Lets an event cap how many can RSVP.",
  inbox: "Notifications bell and page in the sidebar (unfinished upstream).",
  integrations: "Integrations in Unit Settings (a defunct Instagram link; leave off).",
  messages: "Messages: email announcements to members. Who may send: Unit Settings → Policies.",
  payments: "Stripe payments for events (needs Stripe, not set up).",
  planner: "Planner tab in the sidebar, for admins (unfinished upstream).",
  timezone_diagnostics: "Debugging aid for \"off by a day\" reports; leave off."
}.freeze

Flipper::UI.configure do |config|
  config.descriptions_source = ->(keys) { SELFHOST_FLIPPER_DESCRIPTIONS.transform_keys(&:to_s).slice(*keys) }
  config.show_feature_description_in_list = true
end
