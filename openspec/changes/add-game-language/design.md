# Game language

The [localization design](../../../docs/design/localization.md) describes the implementation, integration examples and verification criteria.

Godot loads two native PO catalogs from project settings. Each has the same source keys, including existing Chinese source strings. Explicit source-language entries preserve those strings across fallback. The Language autoload owns selection, F10, shared buttons and the preference file. Identifiers and gameplay state stay independent of locale.

Static controls rely on engine translation. A text binding owned by its control retains a template and values, translates StringName arguments, and renders again on language change or value replacement. Frame-driven displays can format the current state directly. Quick verification compares the catalogs, checks placeholders and scans literal UI sources. Runtime tests cover Godot loading, switching and rebinding.
