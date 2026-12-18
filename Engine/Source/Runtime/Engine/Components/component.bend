# Component: what an actor may have or not have. Unreal's UActorComponent: a new component of the
# engine is one file in this folder (its own type, as Unreal has one header per component in
# Engine/Classes/Components/) and one line in Component below; no actor changes.
#
# What every actor has (its id, name, Transform, parent, tags) is a field of Actor
# (Engine/Source/Runtime/Engine/Scene/scene.bend). What only some actors have is a component, in the actor's list of
# components. An actor has at most one component of each kind.
#
#   Collider{value}            the actor is solid (Engine/Source/Runtime/Engine/Components/collider.bend)
#   Landscape{value}           hills in place of the World's flat ground (Engine/Source/Runtime/Engine/Components/landscape.bend)
#   CharacterMovement{value}   how a character is moving now; only Play puts it there
#                              (Engine/Source/Runtime/Engine/Components/character_movement.bend)
#   Off{component}             a component switched off, with everything it had: whoever asks for a
#                              Collider or a Landscape does not find this one. Unreal's components
#                              have the same switch (UActorComponent's bIsActive; Unity's enabled)
#
# The scene keeps components as a list because a scene is a value that is copied (Play's Stop gives
# back the scene as it was), and a Bend Array has one owner. A system with many actors to go through
# copies the numbers it needs into an Array at the start of its tick.
#
# A project's own components are its scripts (Engine/Source/Runtime/Scripting/attach.bend), not variants of this type.
#
# Limits now:
# - One component of each kind: an actor with two colliders is two actors, one the child of the other.
# - What an actor looks like (its mesh, or its figure for a character) and its scripts are still
#   fields of Actor, not components.
# - A component has no Transform of its own (Unreal's USceneComponent): it sits at its actor's.
# - A character whose Collider is off still walks with the capsule every character has
#   (Engine/Source/Runtime/Physics/bodies.bend).

import Base
import ./landscape.bend as Ls
import ./collider.bend as Col
import ./character_movement.bend as Mov

type Component is Data:
  Component.Collider{value: Col.Collider}
  Component.Landscape{value: Ls.Landscape}
  Component.CharacterMovement{value: Mov.CharacterMovement}
  Component.Off{component: Component}

# A component's kind, by name: the title the editor shows. A component that is off is still of its kind.
def name(p: Component) -> String:
  match p:
    case Component.Collider{_}:
      "Collider"
    case Component.Landscape{_}:
      "Landscape"
    case Component.CharacterMovement{_}:
      "CharacterMovement"
    case Component.Off{q}:
      name(q)

def is_on(p: Component) -> Bool:
  match p:
    case Component.Off{_}:
      False{}
    case _:
      True{}

# The component itself, on or off.
def inner(p: Component) -> Component:
  match p:
    case Component.Off{q}:
      inner(q)
    case _:
      p

def Component.keep(gone: Bool, +h: Component, rest: List<&2, Component>) -> List<&2, Component>:
  match gone:
    case True{}:
      rest
    case False{}:
      h <> rest

# The components without the one of this kind.
def without(ps: List<&2, Component>, +kind: String) -> List<&2, Component>:
  match ps:
    case Nil{}:
      []
    case Con{+h, t}:
      Component.keep(String.eq(name(h), kind), h, without(t, kind))

def has(ps: List<&2, Component>, +kind: String) -> Bool:
  match ps:
    case Nil{}:
      False{}
    case Con{h, t}:
      (String.eq(name(h), kind) || has(t, kind))

# p as h is: off if h is.
def Component.as_was(on: Bool, +p: Component) -> Component:
  match on:
    case True{}:
      p
    case False{}:
      Component.Off{inner(p)}

def Component.swap(here: Bool, +p: Component, +h: Component, rest: List<&2, Component>) -> List<&2, Component>:
  match here:
    case True{}:
      Component.as_was(is_on(h), p) <> rest
    case False{}:
      h <> rest

def Component.replace(ps: List<&2, Component>, +p: Component) -> List<&2, Component>:
  match ps:
    case Nil{}:
      []
    case Con{+h, t}:
      Component.swap(String.eq(name(h), name(p)), p, h, Component.replace(t, p))

def Component.put_if(there: Bool, +ps: List<&2, Component>, +p: Component) -> List<&2, Component>:
  match there:
    case True{}:
      Component.replace(ps, p)
    case False{}:
      List.append(&2, Component, ps, [p])

# The components with p: in the place of the one of its kind, and off if that one was, or last.
def put(+ps: List<&2, Component>, +p: Component) -> List<&2, Component>:
  Component.put_if(has(ps, name(p)), ps, p)

# Every component as if it were on: what an editor shows and changes.
def inners(ps: List<&2, Component>) -> List<&2, Component>:
  match ps:
    case Nil{}:
      []
    case Con{+h, t}:
      inner(h) <> inners(t)

# Is there a component of this kind, and is it on?
def has_on(ps: List<&2, Component>, +kind: String) -> Bool:
  match ps:
    case Nil{}:
      False{}
    case Con{+h, t}:
      ((String.eq(name(h), kind) && is_on(h)) || has_on(t, kind))

def Component.flip(on: Bool, +p: Component) -> Component:
  match on:
    case True{}:
      Component.Off{p}
    case False{}:
      inner(p)

# The components with the one of this kind switched: off if it was on, on if it was off.
def switched(ps: List<&2, Component>, +kind: String) -> List<&2, Component>:
  match ps:
    case Nil{}:
      []
    case Con{+h, t}:
      Bool.pick(Component, String.eq(name(h), kind), Component.flip(is_on(h), h), h) <> switched(t, kind)
