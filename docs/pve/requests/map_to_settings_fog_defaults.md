# Map → Settings/Foundation (owner of autoload/GraphicsPresetManager.gd): fog defaults

Map's WeatherTimeController now drives fog every frame with much lower, readable values:
volumetric 0.0020–0.0050 and analytical 0.0008–0.0032, with clear night at about 0.0022 / 0.0009.
GraphicsPresetManager still sets initial volumetric_fog_density 0.0145/0.0140 and fog_density 0.0042.
Anything without WTC (title or lobby backdrops, the first frame of the world) is therefore murky, and the world pops when WTC takes over.

Request: set GPM's initial values to about volumetric 0.0028 and analytical 0.0012, or skip writing fog densities
when `/root/.../WeatherTimeController` is present.


STATUS: done (Settings). GraphicsPresetManager's initial fog is now volumetric_fog_density 0.0028 (both presets, live env and preset dicts) and analytical fog_density 0.0012 (3 sites). Low/off presets are unchanged (volumetric 0.0). The edit was atomic and passed --check-only.
