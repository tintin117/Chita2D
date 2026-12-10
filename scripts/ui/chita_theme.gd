class_name ChitaTheme extends RefCounted
## Redesigned UI theme (from tools/ui_prototype/index.html): deep-sea slate, hard 3px ink borders, cream text,
## one gold accent per screen. Built in code so the palette lives in one place.

const BG := Color("#081820")
const DEEP := Color("#0b2230")
const SEA := Color("#123a50")
const SLATE := Color("#1a2c3a")
const SLATE2 := Color("#233a4c")
const INK := Color("#0b141b")
const CREAM := Color("#f1ead0")
const MUTED := Color("#9fb2ba")
const GOLD := Color("#f0b545")
const GOLD_HI := Color("#ffd982")
const GOLD_LO := Color("#b47b20")
const CORAL := Color("#ff6a4d")
const FOAM := Color("#46e2c6")
const ALLY := Color("#58c4ff")
const HP := Color("#ff5864")
const LIME := Color("#9fdc6f")

const DISPLAY := preload("res://assets/ui/pixelify_bold.tres")   ## --display: Pixelify Sans 700
const TEXT := preload("res://assets/ui/fira_400.tres")           ## --text: Fira Sans Condensed 400
const TEXT_500 := preload("res://assets/ui/fira_500.tres")
const TEXT_600 := preload("res://assets/ui/fira_600.tres")
const TEXT_700 := preload("res://assets/ui/fira_700.tres")

## A flat box with a hard border. `ledge` is the thicker bottom edge that makes a button read as raised.
static func box(fill: Color, edge: Color = INK, border := 3, ledge := 0, pad := Vector4(16, 8, 16, 8)) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = fill
	s.border_color = edge
	s.set_border_width_all(border)
	if ledge > 0:
		s.border_width_bottom = border + ledge
	s.content_margin_left = pad.x
	s.content_margin_top = pad.y
	s.content_margin_right = pad.z
	s.content_margin_bottom = pad.w + (ledge if ledge > 0 else 0)
	s.anti_aliasing = false
	return s

static func build() -> Theme:
	var t := Theme.new()
	t.default_font = TEXT
	t.default_font_size = 18
	t.set_color("font_color", "Label", CREAM)
	t.set_color("font_shadow_color", "Label", Color(INK, 0.0))
	t.set_stylebox("panel", "PanelContainer", box(SLATE, INK, 3, 0, Vector4(18, 16, 18, 16)))
	t.set_stylebox("panel", "Panel", box(SLATE))
	for kind in ["Button", "OptionButton", "MenuButton"]:
		t.set_font("font", kind, DISPLAY)
		t.set_font_size("font_size", kind, 22)
		t.set_color("font_color", kind, CREAM)
		t.set_color("font_hover_color", kind, Color.WHITE)
		t.set_color("font_pressed_color", kind, CREAM)
		t.set_color("font_focus_color", kind, Color.WHITE)
		t.set_color("font_disabled_color", kind, Color(MUTED, 0.5))
		t.set_stylebox("normal", kind, box(SLATE2, INK, 3, 5))
		t.set_stylebox("hover", kind, box(SEA, INK, 3, 5))
		t.set_stylebox("pressed", kind, box(SLATE, INK, 3, 0, Vector4(16, 11, 16, 5)))
		t.set_stylebox("focus", kind, box(SEA, CREAM, 3, 5))
		t.set_stylebox("disabled", kind, box(Color(SLATE, 0.6), INK, 3, 0))
	# the primary action: gold plate, one per screen
	t.add_type("PrimaryButton")
	t.set_type_variation("PrimaryButton", "Button")
	t.set_color("font_color", "PrimaryButton", INK)
	t.set_color("font_hover_color", "PrimaryButton", INK)
	t.set_color("font_focus_color", "PrimaryButton", INK)
	t.set_stylebox("normal", "PrimaryButton", box(GOLD, INK, 3, 6))
	t.set_stylebox("hover", "PrimaryButton", box(GOLD_HI, INK, 3, 6))
	t.set_stylebox("focus", "PrimaryButton", box(GOLD_HI, CREAM, 3, 6))
	t.set_stylebox("pressed", "PrimaryButton", box(GOLD, INK, 3, 0, Vector4(16, 12, 16, 6)))
	t.set_stylebox("normal", "LineEdit", box(DEEP, INK))
	t.set_stylebox("focus", "LineEdit", box(DEEP, CREAM))
	t.set_color("font_color", "LineEdit", CREAM)
	t.set_color("caret_color", "LineEdit", GOLD)
	t.set_stylebox("background", "ProgressBar", box(INK, INK, 2, 0, Vector4(0, 0, 0, 0)))
	t.set_stylebox("fill", "ProgressBar", box(HP, HP, 0, 0, Vector4(0, 0, 0, 0)))
	_variations(t)
	return t

## Type variations the old theme exposed, so existing scenes keep working.
static func _variations(t: Theme) -> void:
	t.set_type_variation("HudPlate", "PanelContainer")
	t.set_stylebox("panel", "HudPlate", box(Color(DEEP, 0.92), INK, 3, 0, Vector4(12, 8, 12, 8)))
	t.set_type_variation("TitlePill", "Button")
	t.set_stylebox("normal", "TitlePill", box(DEEP, INK, 3, 0, Vector4(18, 4, 18, 4)))
	t.set_type_variation("SmallButton", "Button")
	t.set_font_size("font_size", "SmallButton", 17)
	t.set_type_variation("CardButton", "Button")
	t.set_type_variation("SmallCard", "Button")
	for kind in ["CardButton", "SmallCard"]:
		t.set_stylebox("normal", kind, box(DEEP, INK, 3, 0))
		t.set_stylebox("hover", kind, box(SLATE, SLATE2, 3, 0))
		t.set_stylebox("pressed", kind, box(SLATE, INK, 3, 0))
		t.set_stylebox("focus", kind, box(SLATE, CREAM, 3, 0))
	t.set_type_variation("DisplayLabel", "Label")
	t.set_font("font", "DisplayLabel", DISPLAY)
	t.set_type_variation("TooltipPanel", "PanelContainer")
	t.set_stylebox("panel", "TooltipPanel", box(INK, SLATE2, 3, 0, Vector4(10, 6, 10, 6)))
	t.set_type_variation("TooltipLabel", "Label")
	t.set_color("font_color", "TooltipLabel", CREAM)
	for kind in ["HSlider", "SmallSlider"]:
		t.set_stylebox("slider", kind, box(INK, INK, 2, 0, Vector4(0, 0, 0, 0)))
		t.set_stylebox("grabber_area", kind, box(GOLD, GOLD, 0, 0, Vector4(0, 0, 0, 0)))
		t.set_stylebox("grabber_area_highlight", kind, box(GOLD_HI, GOLD_HI, 0, 0, Vector4(0, 0, 0, 0)))
	t.set_constant("separation", "HBoxContainer", 10)
	t.set_constant("separation", "VBoxContainer", 10)
