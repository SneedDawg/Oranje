class_name PortraitTests
extends RefCounted
## Checks for the portraits. TestSuite runs these with its own tests.


static func problems_with_codes(state: GameState) -> Array[String]:
	var found: Array[String] = []
	for culture: String in state.cultures:
		var problem := Portraits.problem_with(state.cultures[culture].genes)
		if problem != "":
			found.append("%s: %s" % [culture, problem])
	return found


static func missing_pictures(state: GameState) -> Array[String]:
	## Every hat, and every choice that is not meant to be blank, needs a picture.
	var needed: Array[String] = ["background_studio", "neck", "hat_soldier", "outfit_soldier"]
	for pop_class: String in state.classes:
		needed.append("outfit_" + pop_class)
		if not state.classes[pop_class].get("owned", false):   ## Enslaved people go bareheaded.
			needed.append("hat_" + pop_class)
	for slot: Dictionary in Portraits.data().slots:
		if slot.kind == "pick" and slot.name in ["face", "eyes", "nose", "haircut"]:
			for letter: String in slot.letters:
				needed.append(slot.name + "_" + letter)
				if slot.name == "face":
					needed.append("mouth_" + letter)   ## Each kind of face has its own expression.
	for fashion: Dictionary in Portraits.data().fashions:
		for choice: String in fashion.men:
			if fashion.slot == "haircut" or choice != "a":   ## Ornament "a" is a clean face.
				needed.append(fashion.slot + "_" + choice)
		for choice: String in fashion.get("women", []):
			if not Portraits.has_picture(fashion.slot + "_" + choice + "_woman"):
				needed.append(fashion.slot + "_" + choice)
	for layer: Dictionary in Portraits.data().layers:
		for hat: String in layer.get("presses_hair", {}):
			needed.append_array([hat, layer.presses_hair[hat]])
	for choice: String in Portraits.data().tucked:
		needed.append("haircut_" + choice)
	for id: String in state.provinces:
		var backdrop := "background_" + Portraits.ground_of(id)
		if not backdrop in needed:
			needed.append(backdrop)
	return needed.filter(func(name: String) -> bool: return not Portraits.has_picture(name))


static func same(a: Image, b: Image) -> bool:
	return a.get_data() == b.get_data()


static func own_clothes_come_first(state: GameState) -> bool:
	## A people's own clothes win over its family's, then its style's, then everyone's.
	for layer: Dictionary in Portraits.data().layers:
		if layer.picture == "outfit":
			var names := Portraits._names_for(layer, {"dress": "gentry", "garment": "e"}, false, Portraits.wardrobes_of(state, "ostren"), {})
			return names[0] == "outfit_ostren_gentry" and names[1] == "outfit_%s_gentry" % state.cultures.ostren.family and names[-2] == "outfit_native_gentry" and names[-1] == "outfit_gentry"
	return false
