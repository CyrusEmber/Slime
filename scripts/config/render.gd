@tool
extends "res://scripts/config/definition.gd"

@export var weather: String
@export var weather_seed: int

@export_group("天气过渡 · Sunset", "weather_routes__sunset__")
@export var weather_routes__sunset__blend: float
@export var weather_routes__sunset__stay: Vector2
@export var weather_routes__sunset__next: Dictionary

@export_group("天气过渡 · Mist", "weather_routes__mist__")
@export var weather_routes__mist__blend: float
@export var weather_routes__mist__stay: Vector2
@export var weather_routes__mist__next: Dictionary

@export_group("天气过渡 · Cloudy", "weather_routes__cloudy__")
@export var weather_routes__cloudy__blend: float
@export var weather_routes__cloudy__stay: Vector2

@export_group("天气过渡 · Cloudy · Air", "weather_routes__cloudy__air__")
@export var weather_routes__cloudy__air__cloud: float
@export var weather_routes__cloudy__air__wind_speed: float
@export var weather_routes__cloudy__air__gust: float
@export var weather_routes__cloudy__air__temperature: float

@export_group("天气过渡 · Cloudy", "weather_routes__cloudy__")
@export var weather_routes__cloudy__next: Dictionary

@export_group("天气过渡 · Drizzle", "weather_routes__drizzle__")
@export var weather_routes__drizzle__blend: float
@export var weather_routes__drizzle__stay: Vector2

@export_group("天气过渡 · Drizzle · Air", "weather_routes__drizzle__air__")
@export var weather_routes__drizzle__air__cloud: float
@export var weather_routes__drizzle__air__rain: float
@export var weather_routes__drizzle__air__fog: float
@export var weather_routes__drizzle__air__wind_speed: float
@export var weather_routes__drizzle__air__gust: float
@export var weather_routes__drizzle__air__temperature: float

@export_group("天气过渡 · Drizzle", "weather_routes__drizzle__")
@export var weather_routes__drizzle__next: Dictionary

@export_group("天气过渡 · Rainy", "weather_routes__rainy__")
@export var weather_routes__rainy__blend: float
@export var weather_routes__rainy__stay: Vector2

@export_group("天气过渡 · Rainy · Air", "weather_routes__rainy__air__")
@export var weather_routes__rainy__air__wind_speed: float
@export var weather_routes__rainy__air__gust: float
@export var weather_routes__rainy__air__temperature: float

@export_group("天气过渡 · Rainy", "weather_routes__rainy__")
@export var weather_routes__rainy__next: Dictionary

@export_group("天气过渡 · Storm", "weather_routes__storm__")
@export var weather_routes__storm__blend: float
@export var weather_routes__storm__stay: Vector2
@export var weather_routes__storm__next: Dictionary

@export_group("天气过渡 · Easing", "weather_routes__easing__")
@export var weather_routes__easing__blend: float
@export var weather_routes__easing__stay: Vector2

@export_group("天气过渡 · Easing · Air", "weather_routes__easing__air__")
@export var weather_routes__easing__air__rain: float
@export var weather_routes__easing__air__cloud: float
@export var weather_routes__easing__air__fog: float
@export var weather_routes__easing__air__wind_speed: float
@export var weather_routes__easing__air__gust: float
@export var weather_routes__easing__air__temperature: float

@export_group("天气过渡 · Easing", "weather_routes__easing__")
@export var weather_routes__easing__next: Dictionary

@export_group("天气过渡 · Lifting", "weather_routes__lifting__")
@export var weather_routes__lifting__blend: float
@export var weather_routes__lifting__stay: Vector2

@export_group("天气过渡 · Lifting · Air", "weather_routes__lifting__air__")
@export var weather_routes__lifting__air__cloud: float
@export var weather_routes__lifting__air__fog: float
@export var weather_routes__lifting__air__temperature: float

@export_group("天气过渡 · Lifting", "weather_routes__lifting__")
@export var weather_routes__lifting__next: Dictionary

@export_group("天气过渡 · Cooling", "weather_routes__cooling__")
@export var weather_routes__cooling__blend: float
@export var weather_routes__cooling__stay: Vector2

@export_group("天气过渡 · Cooling · Air", "weather_routes__cooling__air__")
@export var weather_routes__cooling__air__cloud: float
@export var weather_routes__cooling__air__rain: float
@export var weather_routes__cooling__air__fog: float
@export var weather_routes__cooling__air__wind_speed: float
@export var weather_routes__cooling__air__temperature: float

@export_group("天气过渡 · Cooling", "weather_routes__cooling__")
@export var weather_routes__cooling__next: Dictionary

@export_group("天气过渡 · Sleet", "weather_routes__sleet__")
@export var weather_routes__sleet__blend: float
@export var weather_routes__sleet__stay: Vector2
@export var weather_routes__sleet__next: Dictionary

@export_group("天气过渡 · Snowfall", "weather_routes__snowfall__")
@export var weather_routes__snowfall__blend: float
@export var weather_routes__snowfall__stay: Vector2
@export var weather_routes__snowfall__next: Dictionary

@export_group("天气过渡 · Blizzard", "weather_routes__blizzard__")
@export var weather_routes__blizzard__blend: float
@export var weather_routes__blizzard__stay: Vector2
@export var weather_routes__blizzard__next: Dictionary

@export_group("天气过渡 · Flurries", "weather_routes__flurries__")
@export var weather_routes__flurries__blend: float
@export var weather_routes__flurries__stay: Vector2

@export_group("天气过渡 · Flurries · Air", "weather_routes__flurries__air__")
@export var weather_routes__flurries__air__snow: float
@export var weather_routes__flurries__air__cloud: float
@export var weather_routes__flurries__air__fog: float
@export var weather_routes__flurries__air__temperature: float

@export_group("天气过渡 · Flurries", "weather_routes__flurries__")
@export var weather_routes__flurries__next: Dictionary

@export_group("天气过渡 · Cold_clear", "weather_routes__cold_clear__")
@export var weather_routes__cold_clear__blend: float
@export var weather_routes__cold_clear__stay: Vector2

@export_group("天气过渡 · Cold_clear · Air", "weather_routes__cold_clear__air__")
@export var weather_routes__cold_clear__air__temperature: float

@export_group("天气过渡 · Cold_clear", "weather_routes__cold_clear__")
@export var weather_routes__cold_clear__next: Dictionary

@export_group("天气参数 · Sunset", "conditions__sunset__")
@export var conditions__sunset__rain: float
@export var conditions__sunset__snow: float
@export var conditions__sunset__wind_speed: float
@export var conditions__sunset__heading: float
@export var conditions__sunset__gust: float
@export var conditions__sunset__cloud: float
@export var conditions__sunset__fog: float
@export var conditions__sunset__temperature: float
@export var conditions__sunset__lightning: float

@export_group("天气参数 · Rainy", "conditions__rainy__")
@export var conditions__rainy__cloud: float
@export var conditions__rainy__fog: float

@export_group("天气参数 · Mist", "conditions__mist__")
@export var conditions__mist__cloud: float
@export var conditions__mist__fog: float
@export var conditions__mist__wind_speed: float
@export var conditions__mist__temperature: float

@export_group("天气参数 · Storm", "conditions__storm__")
@export var conditions__storm__rain: float
@export var conditions__storm__cloud: float
@export var conditions__storm__fog: float
@export var conditions__storm__wind_speed: float
@export var conditions__storm__gust: float
@export var conditions__storm__lightning: float

@export_group("天气参数 · Snowfall", "conditions__snowfall__")
@export var conditions__snowfall__snow: float
@export var conditions__snowfall__cloud: float
@export var conditions__snowfall__fog: float
@export var conditions__snowfall__wind_speed: float
@export var conditions__snowfall__temperature: float

@export_group("天气参数 · Sleet", "conditions__sleet__")
@export var conditions__sleet__snow: float
@export var conditions__sleet__rain: float
@export var conditions__sleet__cloud: float
@export var conditions__sleet__fog: float
@export var conditions__sleet__temperature: float

@export_group("天气参数 · Blizzard", "conditions__blizzard__")
@export var conditions__blizzard__snow: float
@export var conditions__blizzard__cloud: float
@export var conditions__blizzard__fog: float
@export var conditions__blizzard__wind_speed: float
@export var conditions__blizzard__gust: float
@export var conditions__blizzard__temperature: float

@export_group("Sunset", "sunset__")
@export_range(-10000, 10000, 0.0001, "or_less", "or_greater", "hide_slider", "suffix:°") var sunset__elevation_deg: float
@export_range(-10000, 10000, 0.0001, "or_less", "or_greater", "hide_slider", "suffix:°") var sunset__azimuth_deg: float
@export var sunset__key_color: Color
@export var sunset__key_energy: float
@export var sunset__fill_color: Color
@export var sunset__fill_energy: float
@export var sunset__fill_sky_share: float
@export var sunset__white_point: float
@export var sunset__exposure: float
@export_range(-10000, 10000, 0.0001, "or_less", "or_greater", "hide_slider", "suffix:°") var sunset__sun_angular_deg: float
@export var sunset__shadow_blur: float
@export var sunset__glow_threshold: float
@export var sunset__glow_intensity: float
@export var sunset__saturation: float
@export var sunset__contrast: float

@export_group("Rainy", "rainy__")
@export var rainy__key_energy: float
@export var rainy__fill_sky_share: float
@export var rainy__white_point: float
@export var rainy__saturation: float
@export_range(-10000, 10000, 0.0001, "or_less", "or_greater", "hide_slider", "suffix:°") var rainy__sun_angular_deg: float
@export var rainy__glow_intensity: float
@export var rainy__fog_color: Color
@export var rainy__fog_depth_begin: float
@export var rainy__fog_depth_end: float
@export var rainy__fog_density: float
@export var rainy__cloud_coverage: float
@export var rainy__rain_intensity: float

@export_group("镜头", "camera__")
@export_range(-10000, 10000, 0.0001, "or_less", "or_greater", "hide_slider", "suffix:°") var camera__pitch_deg: float
@export_range(-10000, 10000, 0.0001, "or_less", "or_greater", "hide_slider", "suffix:m") var camera__distance_m: float
@export_range(-10000, 10000, 0.0001, "or_less", "or_greater", "hide_slider", "suffix:°") var camera__fov_deg: float
@export var camera__follow_rate: float
@export var camera__shots: Array[Dictionary]
