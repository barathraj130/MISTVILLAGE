# MotionBricks clips (offline)

Clips made with NVIDIA MotionBricks (SOMA model, NVIDIA Open Model Agreement: commercial use allowed) between OUR
OWN poses, on this Mac's CPU, then put on the crowd rig and cleaned up in Blender. Only the result goes into the game.

Now: `godot/assets/people/crowd_sitdown_mb_m.glb`, the men's SitDown (scripts/city/crowd_clips.gd OVERRIDE;
`--oldsitdown` plays the old one).

## Setup (not in git: ~400 MB)

    GIT_LFS_SKIP_SMUDGE=1 git clone --depth 1 https://github.com/NVlabs/motionbricks.git motionbricks_test/mb
    (cd motionbricks_test/mb && git lfs pull --include "motionbricks/assets/onnx/soma/mmm_v6_soma_fp16.onnx,motionbricks/assets/human/soma_base_skel_minimal_no_root.usd")
    uv venv -p 3.12 motionbricks_test/.venv
    uv pip install -p motionbricks_test/.venv/bin/python onnxruntime "warp-lang>=1.17.0" "numpy==2.4.3" "scipy==1.17.1" "usd-core==26.3" trimesh

## The SitDown, step by step (Blender = the Blender 5 binary)

    Blender -b --factory-startup --python tools/motionbricks/our_poses.py -- godot/assets/people/crowd_clips_m.glb SitDown motionbricks_test/offline/out/our_sitdown.npz
    motionbricks_test/.venv/bin/python tools/motionbricks/sitdown.py --tokens 11
    Blender -b --factory-startup --python tools/motionbricks/retarget.py -- motionbricks_test/offline/out/sitdown_mb.npz motionbricks_test/offline/rig
    Blender -b --factory-startup --python tools/motionbricks/make_sitdown.py -- --out godot/assets/people/crowd_sitdown_mb_m.glb
    Blender -b --factory-startup --python tools/motionbricks/compare.py -- motionbricks_test/offline/cmp

- `our_poses.py`: the first and last frame of our clip (standing; seated, the hips 0.41 m back).
- `ort_engine.py`: NVIDIA's SOMA engine with ONNX Runtime in place of TensorRT (CUDA only), Warp on the CPU.
- `sitdown.py`: our two poses onto the SOMA skeleton by bone directions (round trip: 1.9 cm mean), then generated
  (~50-160 ms). `--tokens 11`: 38 frames, 1.27 s (the old clip was 1.25 s).
- `retarget.py`: back onto crowd_m1 by bone directions (`--compare` for the round trip).
- `make_sitdown.py`: lined up with our clip, the fingers and toes from our poses, the first 4 / last 6 frames eased into
  our exact poses (0.00 cm at both ends), the feet pinned by two-bone leg IK (they move at most 1.6 cm/s; the model
  stepped them in and out by ~0.26 m: our stance is wider than it likes), exported with a hidden triangle.

Measured 2026-12-03: the walk it makes from a standing start is a lunge, not a walk (our clips are better there); the
sit-down hinges at the hips with the hands to the thighs. NVIDIA's sample BVH clips are for evaluation only: never as
a clip's start or end.
