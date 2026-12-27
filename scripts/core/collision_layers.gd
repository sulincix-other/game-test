class_name CollisionLayers
extends RefCounted
## Physics layer bit masks shared by gameplay and presentation code.
##
## Keep these values in sync with project.godot layer names. Gameplay code must
## use these constants instead of raw integers so picking and navigation masks
## stay readable as the entity count grows.

## Static world geometry: terrain, rocks, trees and future buildings.
const WORLD: int = 1 << 0
## Selectable heroes. Hero bodies collide with WORLD, not with each other yet.
const HEROES: int = 1 << 1

## Layers parsed when baking navigation meshes.
const NAVIGATION_SOURCE_MASK: int = WORLD
