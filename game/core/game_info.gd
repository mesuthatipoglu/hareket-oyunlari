class_name GameInfo
extends Resource
## Describes one game for the main menu. Each game folder has an `info.tres` of this type:
## res://games/<id>/info.tres

@export var id := ""
@export var title := ""
## One short sentence for kids/parents, shown under the title.
@export var description := ""
## How to play, in very simple words (shown before the first level).
@export_multiline var how_to_play := ""
@export_file("*.tscn") var scene := ""
@export var color := Color("ff8a3d")
@export var icon: Texture2D
## Menu order (lower first).
@export var order := 100
@export var max_level := 10
## Hidden games (examples, tests) are not shown in the menu.
@export var hidden := false
