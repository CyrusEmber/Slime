@tool
extends "res://scripts/config/definition.gd"


@export_group("Islet_sand", "islet_sand__")
@export var islet_sand__shader: String
@export var islet_sand__uniforms: Dictionary

@export_group("Islet_sand · Response", "islet_sand__response__")
@export var islet_sand__response__snow_retention: float
@export var islet_sand__response__snow_slope: float
@export var islet_sand__response__absorption: float
@export var islet_sand__response__film_strength: float
@export var islet_sand__response__film_roughness: float
@export var islet_sand__response__film_specular: float
@export var islet_sand__response__puddle_retention: float
@export var islet_sand__response__runoff_strength: float
@export var islet_sand__response__droplet_retention: float
@export var islet_sand__response__impact_strength: float

@export_group("Valley_ground", "valley_ground__")
@export var valley_ground__shader: String
@export var valley_ground__uniforms: Dictionary

@export_group("Valley_ground · Response", "valley_ground__response__")
@export var valley_ground__response__snow_retention: float
@export var valley_ground__response__snow_slope: float
@export var valley_ground__response__absorption: float
@export var valley_ground__response__film_strength: float
@export var valley_ground__response__film_roughness: float
@export var valley_ground__response__film_specular: float
@export var valley_ground__response__puddle_retention: float
@export var valley_ground__response__runoff_strength: float
@export var valley_ground__response__droplet_retention: float
@export var valley_ground__response__impact_strength: float

@export_group("Valley_cover", "valley_cover__")
@export var valley_cover__shader: String
@export var valley_cover__uniforms: Dictionary

@export_group("Valley_cover · Response", "valley_cover__response__")
@export var valley_cover__response__wet_darkening: float
@export var valley_cover__response__snow_retention: float
@export var valley_cover__response__snow_slope: float
@export var valley_cover__response__wind_response: float
@export var valley_cover__response__wind_stiffness: float
@export var valley_cover__response__absorption: float
@export var valley_cover__response__film_strength: float
@export var valley_cover__response__film_roughness: float
@export var valley_cover__response__film_specular: float
@export var valley_cover__response__puddle_retention: float
@export var valley_cover__response__runoff_strength: float
@export var valley_cover__response__droplet_retention: float
@export var valley_cover__response__impact_strength: float

@export_group("Islet_grass", "islet_grass__")
@export var islet_grass__shader: String
@export var islet_grass__uniforms: Dictionary

@export_group("Islet_grass · Response", "islet_grass__response__")
@export var islet_grass__response__snow_retention: float
@export var islet_grass__response__wind_response: float
@export var islet_grass__response__wind_stiffness: float
@export var islet_grass__response__absorption: float
@export var islet_grass__response__film_strength: float
@export var islet_grass__response__film_roughness: float
@export var islet_grass__response__film_specular: float
@export var islet_grass__response__puddle_retention: float
@export var islet_grass__response__runoff_strength: float
@export var islet_grass__response__droplet_retention: float
@export var islet_grass__response__impact_strength: float

@export_group("Beach_frond", "beach_frond__")
@export var beach_frond__shader: String
@export var beach_frond__uniforms: Dictionary

@export_group("Beach_frond · Response", "beach_frond__response__")
@export var beach_frond__response__drying_rate: float
@export var beach_frond__response__snow_retention: float
@export var beach_frond__response__snow_slope: float
@export var beach_frond__response__wind_response: float
@export var beach_frond__response__wind_stiffness: float
@export var beach_frond__response__absorption: float
@export var beach_frond__response__film_strength: float
@export var beach_frond__response__film_roughness: float
@export var beach_frond__response__film_specular: float
@export var beach_frond__response__puddle_retention: float
@export var beach_frond__response__runoff_strength: float
@export var beach_frond__response__droplet_retention: float
@export var beach_frond__response__impact_strength: float

@export_group("Beach_sedge", "beach_sedge__")
@export var beach_sedge__shader: String
@export var beach_sedge__uniforms: Dictionary

@export_group("Beach_sedge · Response", "beach_sedge__response__")
@export var beach_sedge__response__drying_rate: float
@export var beach_sedge__response__snow_retention: float
@export var beach_sedge__response__snow_slope: float
@export var beach_sedge__response__wind_response: float
@export var beach_sedge__response__wind_stiffness: float
@export var beach_sedge__response__absorption: float
@export var beach_sedge__response__film_strength: float
@export var beach_sedge__response__film_roughness: float
@export var beach_sedge__response__film_specular: float
@export var beach_sedge__response__puddle_retention: float
@export var beach_sedge__response__runoff_strength: float
@export var beach_sedge__response__droplet_retention: float
@export var beach_sedge__response__impact_strength: float

@export_group("Beach_bark", "beach_bark__")
@export var beach_bark__shader: String
@export var beach_bark__uniforms: Dictionary

@export_group("Beach_bark · Response", "beach_bark__response__")
@export var beach_bark__response__wet_darkening: float
@export var beach_bark__response__drying_rate: float
@export var beach_bark__response__snow_retention: float
@export var beach_bark__response__snow_slope: float
@export var beach_bark__response__wind_response: float
@export var beach_bark__response__wind_stiffness: float
@export var beach_bark__response__absorption: float
@export var beach_bark__response__film_strength: float
@export var beach_bark__response__film_roughness: float
@export var beach_bark__response__film_specular: float
@export var beach_bark__response__puddle_retention: float
@export var beach_bark__response__runoff_strength: float
@export var beach_bark__response__droplet_retention: float
@export var beach_bark__response__impact_strength: float

@export_group("Beach_stone", "beach_stone__")
@export var beach_stone__shader: String
@export var beach_stone__uniforms: Dictionary

@export_group("Beach_stone · Response", "beach_stone__response__")
@export var beach_stone__response__drying_rate: float
@export var beach_stone__response__snow_retention: float
@export var beach_stone__response__snow_slope: float
@export var beach_stone__response__absorption: float
@export var beach_stone__response__film_strength: float
@export var beach_stone__response__film_roughness: float
@export var beach_stone__response__film_specular: float
@export var beach_stone__response__puddle_retention: float
@export var beach_stone__response__runoff_strength: float
@export var beach_stone__response__droplet_retention: float
@export var beach_stone__response__impact_strength: float

@export_group("Beach_shell", "beach_shell__")
@export var beach_shell__shader: String
@export var beach_shell__uniforms: Dictionary

@export_group("Beach_shell · Response", "beach_shell__response__")
@export var beach_shell__response__wet_darkening: float
@export var beach_shell__response__drying_rate: float
@export var beach_shell__response__snow_retention: float
@export var beach_shell__response__snow_slope: float
@export var beach_shell__response__absorption: float
@export var beach_shell__response__film_strength: float
@export var beach_shell__response__film_roughness: float
@export var beach_shell__response__film_specular: float
@export var beach_shell__response__puddle_retention: float
@export var beach_shell__response__runoff_strength: float
@export var beach_shell__response__droplet_retention: float
@export var beach_shell__response__impact_strength: float

@export_group("Outpost_wood", "outpost_wood__")
@export var outpost_wood__shader: String
@export var outpost_wood__uniforms: Dictionary

@export_group("Outpost_wood · Response", "outpost_wood__response__")
@export var outpost_wood__response__wet_darkening: float
@export var outpost_wood__response__roughness_wet: float
@export var outpost_wood__response__drying_rate: float
@export var outpost_wood__response__snow_retention: float
@export var outpost_wood__response__snow_slope: float
@export var outpost_wood__response__absorption: float
@export var outpost_wood__response__film_strength: float
@export var outpost_wood__response__film_roughness: float
@export var outpost_wood__response__film_specular: float
@export var outpost_wood__response__puddle_retention: float
@export var outpost_wood__response__runoff_strength: float
@export var outpost_wood__response__droplet_retention: float
@export var outpost_wood__response__impact_strength: float

@export_group("Outpost_masonry", "outpost_masonry__")
@export var outpost_masonry__shader: String
@export var outpost_masonry__uniforms: Dictionary

@export_group("Outpost_masonry · Response", "outpost_masonry__response__")
@export var outpost_masonry__response__wet_darkening: float
@export var outpost_masonry__response__roughness_wet: float
@export var outpost_masonry__response__drying_rate: float
@export var outpost_masonry__response__snow_retention: float
@export var outpost_masonry__response__snow_slope: float
@export var outpost_masonry__response__absorption: float
@export var outpost_masonry__response__film_strength: float
@export var outpost_masonry__response__film_roughness: float
@export var outpost_masonry__response__film_specular: float
@export var outpost_masonry__response__puddle_retention: float
@export var outpost_masonry__response__runoff_strength: float
@export var outpost_masonry__response__droplet_retention: float
@export var outpost_masonry__response__impact_strength: float

@export_group("Island_wood", "island_wood__")
@export var island_wood__shader: String
@export var island_wood__uniforms: Dictionary

@export_group("Island_wood · Response", "island_wood__response__")
@export var island_wood__response__wet_darkening: float
@export var island_wood__response__roughness_wet: float
@export var island_wood__response__drying_rate: float
@export var island_wood__response__snow_retention: float
@export var island_wood__response__snow_slope: float
@export var island_wood__response__absorption: float
@export var island_wood__response__film_strength: float
@export var island_wood__response__film_roughness: float
@export var island_wood__response__film_specular: float
@export var island_wood__response__puddle_retention: float
@export var island_wood__response__runoff_strength: float
@export var island_wood__response__droplet_retention: float
@export var island_wood__response__impact_strength: float

@export_group("Animal_coat", "animal_coat__")
@export var animal_coat__shader: String
@export var animal_coat__uniforms: Dictionary

@export_group("Animal_coat · Response", "animal_coat__response__")
@export var animal_coat__response__wet_darkening: float
@export var animal_coat__response__roughness_wet: float
@export var animal_coat__response__drying_rate: float
@export var animal_coat__response__snow_retention: float
@export var animal_coat__response__snow_slope: float
@export var animal_coat__response__absorption: float
@export var animal_coat__response__film_strength: float
@export var animal_coat__response__film_roughness: float
@export var animal_coat__response__film_specular: float
@export var animal_coat__response__puddle_retention: float
@export var animal_coat__response__runoff_strength: float
@export var animal_coat__response__droplet_retention: float
@export var animal_coat__response__impact_strength: float

@export_group("Pickup_body", "pickup_body__")
@export var pickup_body__shader: String
@export var pickup_body__uniforms: Dictionary

@export_group("Pickup_body · Response", "pickup_body__response__")
@export var pickup_body__response__wet_darkening: float
@export var pickup_body__response__roughness_wet: float
@export var pickup_body__response__drying_rate: float
@export var pickup_body__response__snow_retention: float
@export var pickup_body__response__snow_slope: float
@export var pickup_body__response__absorption: float
@export var pickup_body__response__film_strength: float
@export var pickup_body__response__film_roughness: float
@export var pickup_body__response__film_specular: float
@export var pickup_body__response__puddle_retention: float
@export var pickup_body__response__runoff_strength: float
@export var pickup_body__response__droplet_retention: float
@export var pickup_body__response__impact_strength: float

@export_group("Camp_gel", "camp_gel__")
@export var camp_gel__shader: String
@export var camp_gel__uniforms: Dictionary

@export_group("Camp_gel · Response", "camp_gel__response__")
@export var camp_gel__response__wet_darkening: float
@export var camp_gel__response__roughness_wet: float
@export var camp_gel__response__drying_rate: float
@export var camp_gel__response__snow_retention: float
@export var camp_gel__response__snow_slope: float
@export var camp_gel__response__absorption: float
@export var camp_gel__response__film_strength: float
@export var camp_gel__response__film_roughness: float
@export var camp_gel__response__film_specular: float
@export var camp_gel__response__puddle_retention: float
@export var camp_gel__response__runoff_strength: float
@export var camp_gel__response__droplet_retention: float
@export var camp_gel__response__impact_strength: float

@export_group("Island_stone", "island_stone__")
@export var island_stone__shader: String
@export var island_stone__uniforms: Dictionary

@export_group("Island_stone · Response", "island_stone__response__")
@export var island_stone__response__wet_darkening: float
@export var island_stone__response__roughness_wet: float
@export var island_stone__response__drying_rate: float
@export var island_stone__response__snow_retention: float
@export var island_stone__response__snow_slope: float
@export var island_stone__response__absorption: float
@export var island_stone__response__film_strength: float
@export var island_stone__response__film_roughness: float
@export var island_stone__response__film_specular: float
@export var island_stone__response__puddle_retention: float
@export var island_stone__response__runoff_strength: float
@export var island_stone__response__droplet_retention: float
@export var island_stone__response__impact_strength: float

@export_group("Kiln_clay", "kiln_clay__")
@export var kiln_clay__shader: String
@export var kiln_clay__uniforms: Dictionary

@export_group("Kiln_clay · Response", "kiln_clay__response__")
@export var kiln_clay__response__wet_darkening: float
@export var kiln_clay__response__roughness_wet: float
@export var kiln_clay__response__drying_rate: float
@export var kiln_clay__response__snow_retention: float
@export var kiln_clay__response__snow_slope: float
@export var kiln_clay__response__absorption: float
@export var kiln_clay__response__film_strength: float
@export var kiln_clay__response__film_roughness: float
@export var kiln_clay__response__film_specular: float
@export var kiln_clay__response__puddle_retention: float
@export var kiln_clay__response__runoff_strength: float
@export var kiln_clay__response__droplet_retention: float
@export var kiln_clay__response__impact_strength: float

@export_group("River_bank", "river_bank__")
@export var river_bank__shader: String
@export var river_bank__uniforms: Dictionary

@export_group("River_bank · Response", "river_bank__response__")
@export var river_bank__response__wet_darkening: float
@export var river_bank__response__roughness_wet: float
@export var river_bank__response__drying_rate: float
@export var river_bank__response__snow_retention: float
@export var river_bank__response__snow_slope: float
@export var river_bank__response__absorption: float
@export var river_bank__response__film_strength: float
@export var river_bank__response__film_roughness: float
@export var river_bank__response__film_specular: float
@export var river_bank__response__puddle_retention: float
@export var river_bank__response__runoff_strength: float
@export var river_bank__response__droplet_retention: float
@export var river_bank__response__impact_strength: float

@export_group("Armor_metal", "armor_metal__")
@export var armor_metal__shader: String
@export var armor_metal__uniforms: Dictionary

@export_group("Armor_metal · Response", "armor_metal__response__")
@export var armor_metal__response__wet_darkening: float
@export var armor_metal__response__roughness_wet: float
@export var armor_metal__response__drying_rate: float
@export var armor_metal__response__snow_retention: float
@export var armor_metal__response__snow_slope: float
@export var armor_metal__response__absorption: float
@export var armor_metal__response__film_strength: float
@export var armor_metal__response__film_roughness: float
@export var armor_metal__response__film_specular: float
@export var armor_metal__response__puddle_retention: float
@export var armor_metal__response__runoff_strength: float
@export var armor_metal__response__droplet_retention: float
@export var armor_metal__response__impact_strength: float

@export_group("Armor_leather", "armor_leather__")
@export var armor_leather__shader: String
@export var armor_leather__uniforms: Dictionary

@export_group("Armor_leather · Response", "armor_leather__response__")
@export var armor_leather__response__wet_darkening: float
@export var armor_leather__response__roughness_wet: float
@export var armor_leather__response__drying_rate: float
@export var armor_leather__response__snow_retention: float
@export var armor_leather__response__snow_slope: float
@export var armor_leather__response__absorption: float
@export var armor_leather__response__film_strength: float
@export var armor_leather__response__film_roughness: float
@export var armor_leather__response__film_specular: float
@export var armor_leather__response__puddle_retention: float
@export var armor_leather__response__runoff_strength: float
@export var armor_leather__response__droplet_retention: float
@export var armor_leather__response__impact_strength: float

@export_group("Armor_cloth", "armor_cloth__")
@export var armor_cloth__shader: String
@export var armor_cloth__uniforms: Dictionary

@export_group("Armor_cloth · Response", "armor_cloth__response__")
@export var armor_cloth__response__wet_darkening: float
@export var armor_cloth__response__roughness_wet: float
@export var armor_cloth__response__drying_rate: float
@export var armor_cloth__response__snow_retention: float
@export var armor_cloth__response__snow_slope: float
@export var armor_cloth__response__absorption: float
@export var armor_cloth__response__film_strength: float
@export var armor_cloth__response__film_roughness: float
@export var armor_cloth__response__film_specular: float
@export var armor_cloth__response__puddle_retention: float
@export var armor_cloth__response__runoff_strength: float
@export var armor_cloth__response__droplet_retention: float
@export var armor_cloth__response__impact_strength: float

@export_group("Slime_rock", "slime_rock__")
@export var slime_rock__shader: String
@export var slime_rock__uniforms: Dictionary

@export_group("Slime_rock · Response", "slime_rock__response__")
@export var slime_rock__response__wet_darkening: float
@export var slime_rock__response__roughness_wet: float
@export var slime_rock__response__drying_rate: float
@export var slime_rock__response__snow_retention: float
@export var slime_rock__response__snow_slope: float

@export_group("Slime_gel", "slime_gel__")
@export var slime_gel__shader: String
@export var slime_gel__uniforms: Dictionary

@export_group("Slime_gel · Response", "slime_gel__response__")
@export var slime_gel__response__wet_darkening: float
@export var slime_gel__response__roughness_wet: float
@export var slime_gel__response__drying_rate: float
@export var slime_gel__response__snow_retention: float
@export var slime_gel__response__snow_slope: float
