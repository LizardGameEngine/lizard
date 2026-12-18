# The laws of the editor's shortcuts (Engine/Source/Editor/viewport/keys.bend).
# `bend Engine/Source/Editor/viewport/PROOF.bend` must print ALL PROOFS CHECK.

import Base
import ../../../../node_modules/bend-ui/SPEC.bend as Spec
import ../../../../node_modules/bend-ui/KEYS.bend as K
import ./spec.bend as ES
import ./keys.bend as Keys
import ./transform-gizmo.bend as G
import ../../Runtime/Animation/locomotion.bend as Loco

# LAW: no two keys clash, the engine's and Bend-UI's together.
law engine_keys_never_clash:
  {Spec.key_clashes(K.with_lib(Keys.keymap())) == 0 : U32}

# LAW: the engine takes no key Bend-UI says the browser keeps (⌘/Ctrl + W, T, N, Q, L, R).
law engine_keys_not_reserved:
  {Spec.reserved_keys(Keys.keymap()) == 0 : U32}

# LAW: the engine takes no ⌘/Ctrl + digit: the browser switches tabs with them.
law engine_keys_not_tab_keys:
  {ES.browser_kept(Keys.keymap()) == 0 : U32}

# LAW: no editor key is one the character walks with, so a view key never also walks in Play.
law editor_keys_never_walk:
  {Keys.taken_by(Keys.keymap(), [Loco.context()]) == 0 : U32}

# The Transform tools use the same shortcuts shown in the toolbar.
law move_key_chooses_move:
  {G.from_key(G.key(G.TransformTool.Move{})) == Some{G.TransformTool.Move{}} : Maybe<&2, G.TransformTool>}

law rotate_key_chooses_rotate:
  {G.from_key(G.key(G.TransformTool.Rotate{})) == Some{G.TransformTool.Rotate{}} : Maybe<&2, G.TransformTool>}

law scale_key_chooses_scale:
  {G.from_key(G.key(G.TransformTool.Scale{})) == Some{G.TransformTool.Scale{}} : Maybe<&2, G.TransformTool>}
