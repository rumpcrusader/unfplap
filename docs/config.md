# Config

The config service is the one authority for every global setting, the shipped defaults and the two
player files, the per-character merge, the settings page and the one change notification every edit
produces. It is a Core service with process lifetime. Every setting is a read-only field on one
process-wide instance; a service imports the
handle as `static var C := preload("res://mods/unfplap/config/api.gd").CFG` and reads the field
where it is used. The service owns the file and the generic storage behind per-mare profiles; the
meaning of a consent or participation value belongs to the system that reads it.

## The shipped and player split

The shipped settings document is the only source of a declared default. The shipped characters
document is content rather than settings: the global profile a mare starts from, the shipped
per-mare profiles and the placement rows. Prompts are shipped content too and never part of a
player file. The player keeps a settings document holding the declared values, the section state
and the player placement rows, and a characters document holding profile differences, per-mare
overrides and placement rows; the characters file is absent while the player has no character data.
A player value wins over the shipped value, and an absent player key is filled from the default.

## Declarations and fields

A declaration owns the dotted path, label, help, tab, group, bounds or options and the debug flag;
its value lives only in the shipped document. The declaration and the field carry the same name, so
a mistyped read is a gate failure rather than a runtime one. There is no public setter: the page,
the characters form, the debug placement editor and the two live controls write through the
service's one funnel, which validates the value and assigns the field. A player-facing number is kept inside its declared bounds. A debug number keeps whatever
was stored, and its range only shapes the spin box. A choice or list validates its members instead
of clamping, and a non-finite number falls back to the shipped default. One declaration, one shipped
value and one field read are the whole setting; a service carries no private default, no table copy
and no cache. A service reads its field at use, hot or cold; there is no per-act settings snapshot
and no per-service cache. The act's reaction, camera and dialogue configs are built once at the act
start from the same fields because those services hold state; every feature, presentation and act
value is read where it is used. The debug placement editor lives in the debug service; the config
service exposes the placement reads and writes it needs as `debug_*` methods, so a nudge and a save
still run through the one funnel. Inside the service the documents stay plain dictionaries; only the
declarations, the merged record and the provider result are typed.

## Panels

The panel order is General, Anatomy, Poses, World, Characters and Integrations. A declaration's
position in the catalogue is its position on the page, and a section starts where it first appears.
Poses is injected after Anatomy and is always present: its player rows are the oral and anal
enables, and its tuning rows live in its Debug block. Turning on Enable debug adds one collapsed
Debug section at the end of a tab that has debug rows or debug actions, keeping the same group
names. The Anatomy rows dim while the anatomy pill is Never. In its You section the player part's
pole and tip colours and Rainbow are declared rows beside the preset swatches and Reset; choosing a
preset or editing a colour turns Rainbow off, and Reset returns those settings to their shipped
defaults. The act key is a hidden physical-key setting drawn by hand because a key capture is not
one of the generic widgets. Each section remembers its open state by tab and group. The Unfplap
page is listed by the mod manager's Mods page with a Settings button, and custom mod pages sharing
the settings page hide one another when opened.

## Characters

The Characters form edits one mare's profile: her preferences, consent and participation, plus her
Teat size look. Auto keeps the size chosen for her, and a new size shows up the next time she is
spawned, because it is a look rather than a scoring axis. The form uses the game's own picker over
the merged cast in one mixed list, skipping the global default entry. Edits stage until Save preset,
and Reset to default returns her to her provider or shipped template. Only differences from the
resolved profile are stored, so a later template or provider update still reaches a mare the player
has not edited. Participation is subtractive, and the character list asks a target with no veto, so
an opted-out mare stays selectable.

## The merged cast

`chars` is the only cast the mod sees: the game catalogue's adult mares that carry a shipped profile,
in alphabetical order, then provider ids, then the player's saved ids, then the live adult mares
already tracked. A pony whose identity flags miss her written age carries no profile and never
enters as a base entry. The one `default` entry is the global profile and enumerators skip it;
`anon` is an internal placement scope, never an entry. A lookup returns a complete record whether or
not the id is already in the cast, so a caller never branches on known/unknown, and a queried
unknown id does not join the cast. A lookup the cast does not hold is memoised for the current
settings generation and provider revision, so a hot scan pays a lookup instead of rebuilding a
template.
A record exposes her name, the resolved preference, consent, participation and identity blocks, her
pose blocks, her placement for a body fit, the timing values and the raw merged template. A base
mare's name is the one the game gives her; a provider or live mare takes her provider's name.
Provider ids, names and sources are layers in that same merge: the shipped profiles, then provider
layers in registration order, then the player's sparse differences. A layer belongs to the Node that
registered it and leaves with it.

## Change notification

Every edit ends in one pass, and that pass is the only way a change reaches a service. One real
signal carries it, in connection order; a callable registered twice keeps one place, a released
listener is dropped, and a listener removed during the emission is still called in it and gone from
the next. The game's own four values are read-only mirrors refreshed from the game's `Settings`
autoload, and that refresh emits the same signal; the game key stays internal. A provider layer
reads the same signal for its settings; a body transition is the body component's own event, not a
config edit. The entry never relays a change itself.

The debug switch has one extra signal of its own, and Perf output has one per output half: the
console and the panel. Each is emitted from that pass only when its own value changes, so a write
that keeps it stays silent. The entry connects them straight to the shared log gate and the
profiler and applies the loaded values once when it wires the mod.

## Persistence and migration

Loading reads both player files once, migrates them, merges the result over the defaults and writes
the pair back, so every declared setting ends up in the player's file the first time. Changing a
shipped default therefore reaches only a new player: the existing one keeps their saved choice, and
folding that choice into the shipped document is a deliberate promotion.

A file that cannot be read, is empty, is not an object or carries a newer schema is preserved with
an invalid suffix and replaced from the shipped defaults, and the two files are checked separately,
so a bad characters file never discards the settings file. A schema-10 file is split into the
settings and characters documents, and a characters file that is already present wins over copies
in the settings file. The player files store the mod's stable ids; a file written by the earlier
build that used the game's reworked spellings has its character and placement keys brought back to
their stable ids on load with their values kept, and a stable key beside one wins. Anything older
than that split loses whatever this build no longer declares; the missing declarations take their
shipped defaults and that loss is accepted. A load runs every defined move first and then keeps only
the declared settings and the state the code owns: any other key is erased and the block it empties
is dropped, so a retired setting is a declaration removed from the catalogue, not an entry in a
list. A setting whose stored value moves onto its replacement declares that move.

A write rebuilds both documents from one in-memory view. The pair is not atomic: a failed write
leaves the edit live in memory but unsaved and logs both the path and the errors. Hand editing is
unsupported; the invalid copy is the recovery path.

## Profiles and consent

The default profile resolves the shipped default, then provider layers, then the player's saved
differences. A per-mare profile resolves the same way over her own template, which is why removing
an override returns her to the shipped profile. A live adult mare enters the cast once, when her
body is prepared and the identity gate has accepted her; a young or male body never does. Identity facts
and the resolved consent block are memoised per settings generation and provider revision, so a scan
pays a lookup instead of building a template; consent is handed out as a detached copy. A provider can assert a pony's eligibility,
and that assertion is never a player value. The player's saved block is a sparse difference, and a
clear returns to the provider's default without touching the assertion.

## Providers

A provider is another mod's layer over the shipped profiles. It registers one descriptor for an owner
Node: the id, a source mod id, an optional display name and any of the preference, consent,
eligibility, participation, placement, pose and timing fields. The descriptor carries a schema
version, so a provider asking for a newer one is refused rather than half-applied. `default` and
`anon` are reserved and can never be a mare id. An unknown key is a warning and changes nothing; a
wrong type, an invalid option, a missing source or a reserved id is an error and writes nothing.

A layer belongs to the owner that registered it: the same owner and id replaces it in place, and a
layer leaves when the owner unregisters or its Node exits the tree. Layers stack in registration
order, and the later layer wins per key; the player's saved differences still win over all of them.
Provider data is in memory only. The merged cast and the provider era follow every layer change, so
a consumer that reads the cast or the identity sees the new layer without a reload.

## Invalid shipped data

A shipped document that cannot be used at all is fatal to the load: one problem is logged, the
loaders answer an empty document, no write runs and the entry installs no hooks; the game keeps
running. The schema check enforces the declared path set, each JSON type, option membership and the
player-facing bounds, never a value. An accessor is never named after an engine built-in, because a
preloaded script constant would resolve the built-in instead.

## Extending a setting

A setting is contributed from the service that owns its behaviour: one declaration in the
catalog module for its tab, one value in the shipped document, one field read at the use site. A setting
whose value is not one of the generic widgets is declared hidden and drawn by hand. A rule table or
constant set that repeats setting values is a default copy too; build it from the declared fields
where it is used. A value that must stay playable gets a declared bound and a help line saying why,
never a consumer-side clamp.
