# Function names from the public Transform module, filtered at the script caret.
#
# Limits now:
# - Suggestions cover the Transform module under the `transform` import alias.
# - The list displays matching names. The text editor keeps its own input and caret.

import Base

def Completion.word(+c: Char) -> Bool:
  (Char.is_alpha(c) || Char.is_digit(c) || Char.is_eq(c, '_') || Char.is_eq(c, '.'))

def Completion.keep(ok: Bool, c: Char, rest: List<&2, Char>) -> List<&2, Char>:
  match ok:
    case True{}:
      c <> rest
    case False{}:
      []

def Completion.word_from(cs: List<&2, Char>) -> List<&2, Char>:
  match cs:
    case Nil{}:
      []
    case Con{+h, t}:
      Completion.keep(Completion.word(h), h, Completion.word_from(t))

def token(+before: String) -> String:
  String.reverse(String.from_list(Completion.word_from(String.to_list(String.reverse(before)))))

def Completion.names() -> List<&2, String>:
  ["position", "localPosition", "rotation", "localRotation", "rotationDegrees", "localRotationDegrees",
   "degreesToRadians", "radiansToDegrees", "scale", "localScale", "right", "left", "up", "down", "forward", "backward",
   "setPosition", "setLocalPosition", "setRotation", "setRotationDegrees", "setLocalRotation", "setLocalRotationDegrees", "setLocalScale",
   "reference", "setPositionOf", "setLocalPositionOf", "setRotationOf", "setLocalRotationOf", "setLocalScaleOf", "setParentOf", "detach", "setParent",
   "worldPointNoScale", "localPointNoScale", "relativeTo"]

def Completion.put(ok: Bool, +name: String, rest: List<&2, String>) -> List<&2, String>:
  match ok:
    case True{}:
      name <> rest
    case False{}:
      rest

def Completion.filter(ns: List<&2, String>, +prefix: String) -> List<&2, String>:
  match ns:
    case Nil{}:
      []
    case Con{+h, t}:
      Completion.put(String.starts_with(h, prefix), h, Completion.filter(t, prefix))

def Completion.for_module(valid: Bool, +word: String) -> List<&2, String>:
  match valid:
    case False{}:
      []
    case True{}:
      Completion.filter(Completion.names(), String.drop(word, String.length("transform.")))

def names(+word: String) -> List<&2, String>:
  Completion.for_module(String.starts_with(word, "transform."), word)
