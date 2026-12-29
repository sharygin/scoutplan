# Messages Scoutplan sends

Every email and text the app sends, what triggers it, who gets it, and where to change it.
"Texts" are SMS through Twilio. The wording is in `config/locales/message_cards.en.yml` (and
`jobs.en.yml` for jobs), the emails in `app/views/*_mailer/`, and the texts in
`app/views/sms_notifications/`.

## What applies to all of them

- `:deliver_email` in `/flipper` is the master switch for email. While it is off, none is sent.
- Each member chooses email, text or both on their profile. A youth is only contacted if a parent
  can be too.
- Dates and times are in the unit's time zone.
- Links sign the member in, and stop working after seven days. Calendar links download an `.ics` file.
- Newsletters, prompts, last calls and reminders are scheduled by `ScheduledJobDispatcherJob`, which
  runs every six hours in production (`config/recurring.yml`).

## Automated messages

| Message | Sent when | To | Email, text | Where to change it |
|---|---|---|---|---|
| **Weekly newsletter** (`WeeklyDigestNotifier`) | Once a week, on the unit's day and hour | All members | Both | Settings > Automated messages: on/off, day, hour, how far ahead, how many events, and a note at the top. A member's "Show RSVP counts for all events in messages" switch, which only admins can change, adds counts to every event here and in the other emails with an event card. Only admins and organizers get the link to the dashboard beside them. |
| **RSVP prompt** (`RsvpNagNotifier`) | Once a week, on the unit's day and hour, about the next open event only | Everyone in a family where somebody asked hasn't answered, so a half-finished RSVP is still prompted. For an event with tags: those with a tag, and the parents of any youth among them | Both | Settings > Automated messages > RSVP prompts: on/off, day, hour |
| **RSVP last call** (`RsvpLastCallNotifier`) | Once per event, 36 hours before the end of the day RSVPs close, moved to between 9 AM and 6 PM. | Active members who are asked and haven't answered, and the parents of any youth among them. An event with tags asks only members with one of them | Both | Settings > Automated messages > RSVP last calls. It doesn't depend on the weekly prompts. |
| **Event reminder** (`EventReminderNotifier`) | 12 hours before the start, moved to between 9 AM and 6 PM | With RSVPs: those going, and the parents of any youth. Without: all active members, or for an event with tags, those with a tag; and the parents of any youth. | Both | Settings > Automated messages > Event reminders turns all of them on or off. Each event has its own switch, which starts at its category's default. |

## Sent when somebody does something

Settings > Automated messages lists these for admins under "Also sent", except the first, which has a
switch there.

| Message | Sent when | To | Email, text | Where to change it |
|---|---|---|---|---|
| **RSVP confirmation** (`EventRsvpConfirmation`) | An answer is given or changed, before the event starts | The member the answer is for | Both | Settings > Automated messages > RSVP confirmations, for all of the unit's events. Off to start with. An organizer changing answers on the dashboard can also choose not to send them. |
| **RSVP approval** (`EventRsvpConfirmation`) | A youth answers for themselves; again when a parent has approved it | The youth's whole family; then the youth | Both | Always sent. Whether youth can RSVP is set in Settings > Policies, on the event and on the youth's profile. |
| **Event cancelled** (`EventCancellationNotifier`) | An event is cancelled, unpublished or deleted from the Cancel Event dialog | The audience picked there | Both | The dialog: who is told, and a note |
| **Time slot cancelled** (`EventShiftCancellationNotifier`) | An organizer removes one of an event's time slots, and others are left, before the event starts. Not when the last one is removed: the event then has no time slots, and everyone going still is. | Those who had picked it and, for youth, their parents. One message for a family, saying who is still going to what and who has to answer again | Both | The dialog that asks about cancelling it: whether to tell people, and a note |
| **Job confirmed** (`EventJobConfirmationNotifier`) | An organizer confirms a volunteer or assigns someone to a job. One email for everything saved at once, including jobs they are no longer needed for | That member | Email | Sent unless the organizer unticks "Send a confirmation" when saving |
| **No longer needed for a job** (`EventJobReleaseNotifier`) | Before the event starts, an organizer un-confirms someone on the dashboard, moves someone confirmed for a job out of Going, removes a job from the event, or changes the time slots of someone in another family. Not when members or their families change their own answer | That member | Email | On the dashboard, sent unless the organizer unticks "Send a confirmation" when saving. Otherwise always sent |
| **Organizer assigned** (`EventOrganizerAssignmentNotifier`) | Somebody else makes a member an organizer of an event | That member | Email | Always sent |
| **Message** (`MessageNotifier`) | A message is sent, or its scheduled time comes. "Share documents" in the document library starts one with links to the documents | The recipients chosen. A preview goes only to its author. | Both; the text says to check email | Settings > Policies sets who can send messages |
| **Sign-in link** (`UserMailer#session_email`) | Somebody asks to sign in by email. The link lasts an hour. | That person | Email | Always sent |

Some texts are also sent in reply to a text from a member (`app/texters/`), such as a list of events
or help.

## In the code, but never sent

- **Organizer event brief** (`OrganizerPrepNotifier`): nothing schedules `OrganizerPrepJob`.
- **Unrecognized inbound mail** (`OverflowMailNotifier`): names a mailer method that doesn't exist, so
  it fails instead of reaching the unit's admins.
- **RSVPs are open** (`NotifyRsvpOpeningJob`) and the **organizers' daily RSVP email**
  (`EventRsvpOrganizerNotifier`): nothing uses them. The newsletter's organizer row replaced the
  second.
- **Member alert switches**: a member's profile saves a choice for each kind of message, but only the
  email and text choices are used when sending.
