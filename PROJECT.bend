# The projects this engine knows, and the one it opens.
#
# A project is a folder in Projects/:
#
#   Projects/<folder>/
#     scenes/<Scene>.bend         a scene's code: start() gives its actors, rules() what they do
#     scenes/saved/<Scene>.bend   what the editor saved for it (Engine/Source/Runtime/Engine/Scene/save.bend)
#     scripts/<Script>.bend       a component with state for each actor it is attached to
#     systems/<System>.bend       start(scene) once and update(scene, dt) every tick
#     shaders/                    its shaders (Engine/Source/Programs/shaders/catalog.js)
#     project_generated.bend      its registry: every scene and script above, imported
#                                 (Engine/Source/Programs/project/registry.js writes it; not tracked)
#
# A project has any number of scenes, as a Unity or Godot project does; one is its main scene, the
# one it opens with (Godot's application/run/main_scene), here main(). The engine (Engine/Source/Runtime/) and the
# editor (Engine/Source/Editor/) are shared by every project.
#
# Why a written list of projects and not "every folder in Projects/": a Bend import is fixed, and a
# project nobody imports does not exist for the compiler. The gain: one law checks every project's
# main scene at once, and adding a project makes the compiler point at every match below that
# misses it. Inside a project, its scenes and scripts are found by the registry, so a new scene or
# script needs no line here.
#
# Limits now:
# - Which project opens is this file's open() (or the page's ?project=); there is no project
#   picker in the editor.
# - The build (bun run build) bundles every project listed here, the mannequin's skin with them.
#   Nothing from refs/ may ever be listed: refs/ is for third-party assets kept only for study,
#   which never ship (Engine/Source/Programs/check.ts fails if anything outside refs/ imports from it).

import Base
import ./Engine/Source/Runtime/Engine/Scene/scene.bend as S
import ./Engine/Source/Runtime/Engine/Scene/camera.bend as Cam
import ./Engine/Source/Runtime/Scripting/rule.bend as R
import ./Engine/Source/Runtime/Play/play.bend as Play
import ./Engine/Source/Runtime/Scripting/problem.bend as Pb
import ./Engine/Source/Runtime/Scripting/game_object.bend as GameObject
import ./Engine/Source/Runtime/Scripting/script.bend as Script
import ./Engine/Source/Runtime/Scripting/value.bend as Val
import ./Engine/Source/Runtime/Scripting/attach.bend as At
import ./Projects/prefabs.bend as Pre
import ./Projects/water/project_generated.bend as WaterP
import ./Projects/character/project_generated.bend as CharacterP
import ./Projects/mannequin/project_generated.bend as MannequinP
import ./Projects/animation/project_generated.bend as AnimationP
import ./Projects/arena/project_generated.bend as ArenaP

type Project is Data:
  Water{}
  Character{}
  Mannequin{}
  Animation{}
  Arena{}

# Which project opens. Change this one line.
def open() -> Project: Animation{}

def name(p: Project) -> String:
  match p:
    case Water{}:
      "Water"
    case Character{}:
      "Character"
    case Mannequin{}:
      "Mannequin"
    case Animation{}:
      "Animation"
    case Arena{}:
      "Arena"

def folder(p: Project) -> String:
  match p:
    case Water{}:
      "water"
    case Character{}:
      "character"
    case Mannequin{}:
      "mannequin"
    case Animation{}:
      "animation"
    case Arena{}:
      "arena"

# The scene a project opens with (a file of its scenes/).
def main(p: Project) -> String:
  match p:
    case Water{}:
      "Water"
    case Character{}:
      "Character"
    case Mannequin{}:
      "Mannequin"
    case Animation{}:
      "Animation"
    case Arena{}:
      "Arena"

def pick_project(c: Bool, a: Project, b: Project) -> Project:
  match c:
    case True{}:
      a
    case False{}:
      b

# A preview link can open a project explicitly. Unknown names use the default.
def preview(+slug: String) -> Project:
  pick_project(String.eq(slug, "water"), Water{},
  pick_project(String.eq(slug, "character"), Character{},
  pick_project(String.eq(slug, "mannequin"), Mannequin{},
  pick_project(String.eq(slug, "animation"), Animation{},
  pick_project(String.eq(slug, "arena"), Arena{}, open())))))

# ---------- Scenes (each project's registry) ----------

def scenes(p: Project) -> List<&2, String>:
  match p:
    case Water{}:
      WaterP.scenes()
    case Character{}:
      CharacterP.scenes()
    case Mannequin{}:
      MannequinP.scenes()
    case Animation{}:
      AnimationP.scenes()
    case Arena{}:
      ArenaP.scenes()

def has(xs: List<&2, String>, +x: String) -> Bool:
  match xs:
    case Nil{}:
      False{}
    case h <> t:
      (String.eq(h, x) || has(t, x))

def pick_s(c: Bool, +a: String, +b: String) -> String:
  match c:
    case True{}:
      a
    case False{}:
      b

# The scene a link asks for, when the project has it; its main scene otherwise.
def scene_named(+p: Project, +want: String) -> String:
  pick_s(has(scenes(p), want), want, main(p))

# A scene as its code makes it, before what was saved (Engine/Source/Runtime/Engine/Scene/save.bend compares with it).
def code(+p: Project, +sc: String) -> S.Scene:
  match p:
    case Water{}:
      WaterP.code(sc)
    case Character{}:
      CharacterP.code(sc)
    case Mannequin{}:
      MannequinP.code(sc)
    case Animation{}:
      AnimationP.code(sc)
    case Arena{}:
      ArenaP.code(sc)

# A scene as it opens: its code with what the editor saved put back.
def opened(+p: Project, +sc: String) -> S.Scene:
  match p:
    case Water{}:
      WaterP.opened(sc)
    case Character{}:
      CharacterP.opened(sc)
    case Mannequin{}:
      MannequinP.opened(sc)
    case Animation{}:
      AnimationP.opened(sc)
    case Arena{}:
      ArenaP.opened(sc)

# What a scene's actors do in Play (Engine/Source/Runtime/Scripting/rule.bend): the rules the editor saved, or its code's.
def scene_rules(+p: Project, +sc: String) -> List<&2, R.Rule>:
  match p:
    case Water{}:
      WaterP.rules(sc)
    case Character{}:
      CharacterP.rules(sc)
    case Mannequin{}:
      MannequinP.rules(sc)
    case Animation{}:
      AnimationP.rules(sc)
    case Arena{}:
      ArenaP.rules(sc)

# Did the editor save a scene's rules? Then they are its rules.
def has_saved_rules(+p: Project, +sc: String) -> Bool:
  match p:
    case Water{}:
      WaterP.own_rules(sc)
    case Character{}:
      CharacterP.own_rules(sc)
    case Mannequin{}:
      MannequinP.own_rules(sc)
    case Animation{}:
      AnimationP.own_rules(sc)
    case Arena{}:
      ArenaP.own_rules(sc)

# The actors made in the editor in a scene, and the actors of its code deleted there.
def made(+p: Project, +sc: String) -> List<&2, Pre.Made>:
  match p:
    case Water{}:
      WaterP.made(sc)
    case Character{}:
      CharacterP.made(sc)
    case Mannequin{}:
      MannequinP.made(sc)
    case Animation{}:
      AnimationP.made(sc)
    case Arena{}:
      ArenaP.made(sc)

def removed(+p: Project, +sc: String) -> List<&2, String>:
  match p:
    case Water{}:
      WaterP.removed(sc)
    case Character{}:
      CharacterP.removed(sc)
    case Mannequin{}:
      MannequinP.removed(sc)
    case Animation{}:
      AnimationP.removed(sc)
    case Arena{}:
      ArenaP.removed(sc)

# Extra tag choices saved by the editor for this scene.
def tag_options(+p: Project, +sc: String) -> List<&2, String>:
  match p:
    case Water{}:
      WaterP.tag_options(sc)
    case Character{}:
      CharacterP.tag_options(sc)
    case Mannequin{}:
      MannequinP.tag_options(sc)
    case Animation{}:
      AnimationP.tag_options(sc)
    case Arena{}:
      ArenaP.tag_options(sc)

# A project's main scene, as it opens, and its rules (what a published game plays).
def start(+p: Project) -> S.Scene:
  opened(p, main(p))

def rules(+p: Project) -> List<&2, R.Rule>:
  scene_rules(p, main(p))

def scene(+p: Project) -> S.Scene:
  code(p, main(p))

# The scene the editor opens with.
def opening() -> S.Scene:
  start(open())

# ---------- Play, with the project's scripts ----------

# One browser frame of Play, with the project's scripts (Engine/Source/Runtime/Play/play.bend's frame_with).
def frame(+p: Project, +x: Play.Session, +dt: F32, +reduce: Bool) -> Play.Session:
  match p:
    case Water{}:
      Play.frame_with(~WaterP.start, ~WaterP.update, ~WaterP.call, ~WaterP.declared, x, dt, reduce)
    case Character{}:
      Play.frame_with(~CharacterP.start, ~CharacterP.update, ~CharacterP.call, ~CharacterP.declared, x, dt, reduce)
    case Mannequin{}:
      Play.frame_with(~MannequinP.start, ~MannequinP.update, ~MannequinP.call, ~MannequinP.declared, x, dt, reduce)
    case Animation{}:
      Play.frame_with(~AnimationP.start, ~AnimationP.update, ~AnimationP.call, ~AnimationP.declared, x, dt, reduce)
    case Arena{}:
      Play.frame_with(~ArenaP.start, ~ArenaP.update, ~ArenaP.call, ~ArenaP.declared, x, dt, reduce)

# After the camera moved in a frame of Play, with the project's scripts (Engine/Source/Runtime/Play/play.bend's
# looked_with): their PostUpdateWork, and the frame's end.
def looked(+p: Project, +x: Play.Session, +cam: Cam.Cam, +dt: F32, +reduce: Bool) -> Play.Session:
  match p:
    case Water{}:
      Play.looked_with(~WaterP.call, ~WaterP.declared, x, cam, dt, reduce)
    case Character{}:
      Play.looked_with(~CharacterP.call, ~CharacterP.declared, x, cam, dt, reduce)
    case Mannequin{}:
      Play.looked_with(~MannequinP.call, ~MannequinP.declared, x, cam, dt, reduce)
    case Animation{}:
      Play.looked_with(~AnimationP.call, ~AnimationP.declared, x, cam, dt, reduce)
    case Arena{}:
      Play.looked_with(~ArenaP.call, ~ArenaP.declared, x, cam, dt, reduce)

# Step (one frame, one tick long, while paused), with the project's scripts.
def step(+p: Project, +x: Play.Session) -> Play.Session:
  match p:
    case Water{}:
      Play.step_with(~WaterP.start, ~WaterP.update, ~WaterP.call, ~WaterP.declared, x)
    case Character{}:
      Play.step_with(~CharacterP.start, ~CharacterP.update, ~CharacterP.call, ~CharacterP.declared, x)
    case Mannequin{}:
      Play.step_with(~MannequinP.start, ~MannequinP.update, ~MannequinP.call, ~MannequinP.declared, x)
    case Animation{}:
      Play.step_with(~AnimationP.start, ~AnimationP.update, ~AnimationP.call, ~AnimationP.declared, x)
    case Arena{}:
      Play.step_with(~ArenaP.start, ~ArenaP.update, ~ArenaP.call, ~ArenaP.declared, x)

# The project's scripts that do not compile (Engine/Source/Runtime/Scripting/problem.bend): while there is one, Play
# does not start (to_mode below) and the build stops (Engine/Source/Programs/project/registry.js).
def problems(+p: Project) -> List<&2, Pb.Problem>:
  match p:
    case Water{}:
      WaterP.problems()
    case Character{}:
      CharacterP.problems()
    case Mannequin{}:
      MannequinP.problems()
    case Animation{}:
      AnimationP.problems()
    case Arena{}:
      ArenaP.problems()

# The scripts an actor of this project may carry (Add Component > Script), each one's fields when it
# is attached (its initial()), and where it runs (Engine/Source/Runtime/Scripting/game_object.bend's Runs).
def scripts(+p: Project) -> List<&2, String>:
  match p:
    case Water{}:
      WaterP.scripts()
    case Character{}:
      CharacterP.scripts()
    case Mannequin{}:
      MannequinP.scripts()
    case Animation{}:
      AnimationP.scripts()
    case Arena{}:
      ArenaP.scripts()

def defaults(+p: Project, +name: String) -> Val.Value:
  match p:
    case Water{}:
      WaterP.defaults(name)
    case Character{}:
      CharacterP.defaults(name)
    case Mannequin{}:
      MannequinP.defaults(name)
    case Animation{}:
      AnimationP.defaults(name)
    case Arena{}:
      ArenaP.defaults(name)

# Did an edit change a field of an attachment (Engine/Source/Runtime/Scripting/attach.bend's edited)?
def edited(+before: List<&2, At.Attached>, +after: List<&2, At.Attached>) -> Bool:
  At.edited(before, after)

# An actor's attachments after an edit in the editor, each field the edit changed gone through its
# script's on_validate (Engine/Source/Runtime/Scripting/attach.bend's validated).
def validated(+p: Project, +before: List<&2, At.Attached>, +after: List<&2, At.Attached>) -> List<&2, At.Attached>:
  match p:
    case Water{}:
      At.validated(~WaterP.validated, before, after)
    case Character{}:
      At.validated(~CharacterP.validated, before, after)
    case Mannequin{}:
      At.validated(~MannequinP.validated, before, after)
    case Animation{}:
      At.validated(~AnimationP.validated, before, after)
    case Arena{}:
      At.validated(~ArenaP.validated, before, after)

def runs(+p: Project, +name: String) -> Script.Runs:
  match p:
    case Water{}:
      WaterP.runs(name)
    case Character{}:
      CharacterP.runs(name)
    case Mannequin{}:
      MannequinP.runs(name)
    case Animation{}:
      AnimationP.runs(name)
    case Arena{}:
      ArenaP.runs(name)

def offers_go(+p: Project, ns: List<&2, String>) -> List<&2, At.Offer>:
  match ns:
    case Nil{}:
      []
    case Con{+h, t}:
      At.Offer{h, defaults(p, h), Script.runs_name(runs(p, h))} <> offers_go(p, t)

# What the Inspector's Add Component > Script offers: each script, its fields, where it runs.
def offers(+p: Project) -> List<&2, At.Offer>:
  offers_go(p, scripts(p))

# The toolbar's mode (0 editing, 1 playing, 2 paused), for this project: Play waits while one of its
# scripts does not compile (Engine/Source/Runtime/Play/play.bend's to_mode_checked).
def to_mode(+p: Project, +x: Play.Session, +want: U32) -> Play.Session:
  Play.to_mode_checked(x, want, problems(p))

# ---------- The camera ----------

# Where the editor's camera starts: the whole Water, or a person up close.
def camera(p: Project) -> Cam.Cam:
  match p:
    case Water{}:
      Cam.start()
    case Character{}:
      Cam.close_up()
    case Mannequin{}:
      Cam.close_up()
    case Animation{}:
      Cam.close_up()
    case Arena{}:
      Cam.start()

def opening_camera() -> Cam.Cam:
  camera(open())
