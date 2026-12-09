# Islet visual — spec

> status: active
> lane: visual

## S1 Shore silhouette

The shore has a clean contour and stones have readable planes at play distance.

**Acceptance:** inspected in `hero` and `beach` shots; silhouette not broken by floating props.

## S2 Terrain colour by height and slope

Vertex colour is computed only from height and slope. Transitions are `smoothstep`, not noise.

**Acceptance:** wet-sand band visible with water disabled.

## S3 Sunset lighting

One warm directional key (10–14 deg elevation), one cool ambient fill. Shadows soft and blue-shifted.

**Acceptance:** `shadow_hue_deg` 190–260, `clip_high` < 0.005.

## S4 Water depth tint and foam

Water tinted in three depth steps. Foam line present at shore.

**Acceptance:** `water_depth_span` > 0.10, `foam_contrast` > 0.06.

## S5 Grass clumps

Grass patches leave open sand between them.

**Acceptance:** gaps visible from play camera in `grass_detail` shot.
