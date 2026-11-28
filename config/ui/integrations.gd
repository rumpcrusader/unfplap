extends RefCounted
## The catalog-driven Integrations tab: one collapsible section per supported mod, open by default.
## There is no installed/mismatch state; only the catalog decides what is listed.

const TYPES := preload("res://mods/unfplap/config/types.gd")
const WIDGETS := preload("res://mods/unfplap/config/ui/widgets.gd")
const PAGE := preload("res://mods/unfplap/config/ui/page.gd")
const INTEGRATIONS_CATALOG := preload("res://mods/unfplap/shared/integrations.gd")
const GAME := preload("res://mods/unfplap/config/game.gd")
const STYLE := GAME.MenuStyle


## The catalog-driven Integrations tab: one collapsible section per supported mod, open by default.
## There is no installed/mismatch state; only the catalog decides what is listed.
static func build_integrations(list: VBoxContainer, font_size: int, page: Node,
		ctx: TYPES.UiContext, actions_builder := Callable()) -> Control:
	experimental_notice(list, font_size)
	var providers: Array[Dictionary] = INTEGRATIONS_CATALOG.all()
	if providers.is_empty():
		list.add_child(STYLE.label("No supported integrations in this build.", "Faint",
			font_size - 5))
	var drawn: Dictionary = {}
	for provider: Dictionary in providers:
		var mod_id := str(provider.get("mod_id", ""))
		var title := "%s by %s" % [str(provider.get("mod_name", "")),
			str(provider.get("author", ""))]
		var section_key := "Mods/" + (mod_id if not mod_id.is_empty() else title)
		var open := bool(ctx.section_open.call(TYPES.INTEGRATIONS, section_key))
		if list.get_child_count() > 0:
			list.add_child(HSeparator.new())
		var header := WIDGETS.heading(title, font_size, false, open)
		list.add_child(header)
		var body := VBoxContainer.new()
		body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		body.add_theme_constant_override("separation", 6)
		body.visible = open
		header.toggled.connect(func(on: bool) -> void:
			ctx.set_section_open.call(TYPES.INTEGRATIONS, section_key, on)
			body.visible = on)
		list.add_child(body)
		integration_version(body, provider, font_size)
		var features: Variant = provider.get("features", [])
		if features is Array:
			for raw: Variant in features as Array:
				var name := str(raw)
				var setting := PAGE.decl(ctx, name)
				if setting == null or setting.debug or drawn.has(name):
					continue
				drawn[name] = true
				WIDGETS.add_row(body, setting, font_size, page, ctx)
	# A declaration without a catalog entry must never become an invisible setting.
	for setting: TYPES.Declaration in PAGE.decls_for(ctx, TYPES.INTEGRATIONS):
		if setting.debug or drawn.has(setting.name):
			continue
		drawn[setting.name] = true
		WIDGETS.add_row(list, setting, font_size, page, ctx)
	# Debug-only integration switches and actions stay behind Enable debug, in the tab's one
	# Debug block.
	return PAGE.build(list, TYPES.INTEGRATIONS, font_size, page, ctx, actions_builder, true)


## The Integrations tab opens with the blue Experimental banner. It is the tab's only status
## block: the provider sections below stay catalog-driven and carry no installed/mismatch state.
static func experimental_notice(list: VBoxContainer, font_size: int) -> void:
	var panel := PanelContainer.new()
	panel.name = "IntegrationsExperimental"
	var style := STYLE.box(Color(STYLE.sky(), 0.16), Color(STYLE.sky(), 0.8), 1)
	panel.add_theme_stylebox_override("panel", STYLE.rounded(style))
	var label := STYLE.label("Experimental", "", font_size - 4)
	label.add_theme_color_override("font_color", STYLE.sky())
	panel.add_child(label)
	list.add_child(panel)


static func integration_version(parent: VBoxContainer, provider: Dictionary,
		font_size: int) -> void:
	var hint := STYLE.label("Verified with version: %s" % str(provider.get("verified_version", "")),
		"Faint", font_size - 5)
	hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	parent.add_child(hint)
