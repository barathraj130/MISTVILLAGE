"""The game's SitDown made with MotionBricks, between our OWN poses (the first and last frame of crowd_clips_m.glb's
SitDown: standing, and seated with the hips 0.41 m back), converted to the SOMA skeleton by bone directions.

    motionbricks_test/.venv/bin/python tools/motionbricks/sitdown.py [--tokens 11] [--poses our_sitdown] [--name sitdown]
(any clip of ours: --poses names our_poses.py's npz in out/, --name the files it writes: <name>_mb.npz ...)
Writes out/sitdown_mb.npz (the generated motion, as generate.py's) and out/sitdown_ends.npz (our two poses as SOMA
poses, for the round-trip check).
"""
import sys
import time
from pathlib import Path

sys.path.insert(0, str(Path(__file__).parent))
import ort_engine  # noqa: F401,E402

import numpy as np  # noqa: E402
import warp as wp  # noqa: E402
from scipy.spatial.transform import Rotation as R  # noqa: E402

from motionbricks.io.usd import load_skeleton_from_usd  # noqa: E402
from motionbricks.io.utils import SOMA_SKELETON_PRIM_PATH, get_asset_file  # noqa: E402
from motionbricks.model.config import MotionBricksInferenceConfig  # noqa: E402
from motionbricks.model.soma.contract import SOMA_N1_FP16_ONNX_PATH  # noqa: E402
from motionbricks.model.soma.engine import MotionBricksSOMAEngine  # noqa: E402
from motionbricks.utils.space_conversion_utils import FacingDirectionType, SpaceConverter  # noqa: E402

OUT = Path(__file__).resolve().parents[2] / "motionbricks_test" / "offline" / "out"
SEED = int(sys.argv[sys.argv.index("--seed") + 1]) if "--seed" in sys.argv else 0
POSES = sys.argv[sys.argv.index("--poses") + 1] if "--poses" in sys.argv else "our_sitdown"
NAME = sys.argv[sys.argv.index("--name") + 1] if "--name" in sys.argv else "sitdown"
TOKENS = tuple(int(x) for x in sys.argv[sys.argv.index("--tokens") + 1].split(",")) if "--tokens" in sys.argv else None


def to_soma(v):
    """Ours (Z up, facing -Y) to SOMA model space (Y up, facing +Z)."""
    return np.array([v[0], v[2], -v[1]])


def basis(p, s):
    p = p / np.linalg.norm(p)
    s = s - p * s.dot(p)
    s = s / np.linalg.norm(s)
    return np.stack([p, s, np.cross(p, s)], axis=1)


def soma_fk(local, parents):
    n = len(parents)
    pos, rot = np.zeros((n, 3)), [None] * n
    for j in range(n):
        lr = R.from_quat(local[j, 3:7])
        if parents[j] < 0:
            pos[j], rot[j] = local[j, :3], lr
        else:
            pos[j] = pos[parents[j]] + rot[parents[j]].apply(local[j, :3])
            rot[j] = rot[parents[j]] * lr
    return pos, rot


# SOMA joint: (SOMA primary from, to), (secondary from, to), our primary, our secondary ("H:" head, "T:" tail of a bone)
def side(s, o):
    return {
        f"{s}Shoulder": ((f"{s}Shoulder", f"{s}Arm"), ("Chest", "Neck1"), (f"H:clavicle_{o}", f"H:upperarm_{o}"), ("H:spine_03", "H:neck_01")),
        f"{s}Arm": ((f"{s}Arm", f"{s}ForeArm"), (f"{s}Hand", f"{s}HandThumbEnd"), (f"H:upperarm_{o}", f"H:lowerarm_{o}"), (f"H:hand_{o}", f"T:thumb_03_{o}")),
        f"{s}ForeArm": ((f"{s}ForeArm", f"{s}Hand"), (f"{s}Hand", f"{s}HandThumbEnd"), (f"H:lowerarm_{o}", f"H:hand_{o}"), (f"H:hand_{o}", f"T:thumb_03_{o}")),
        f"{s}Hand": ((f"{s}Hand", f"{s}HandMiddleEnd"), (f"{s}Hand", f"{s}HandThumbEnd"), (f"H:hand_{o}", f"T:middle_03_{o}"), (f"H:hand_{o}", f"T:thumb_03_{o}")),
        f"{s}Leg": ((f"{s}Leg", f"{s}Shin"), (f"{s}Foot", f"{s}ToeBase"), (f"H:thigh_{o}", f"H:calf_{o}"), (f"H:foot_{o}", f"H:ball_{o}")),
        f"{s}Shin": ((f"{s}Shin", f"{s}Foot"), (f"{s}Foot", f"{s}ToeBase"), (f"H:calf_{o}", f"H:foot_{o}"), (f"H:foot_{o}", f"H:ball_{o}")),
        f"{s}Foot": ((f"{s}Foot", f"{s}ToeBase"), (f"{s}Foot", f"{s}Shin"), (f"H:foot_{o}", f"H:ball_{o}"), (f"H:foot_{o}", f"H:calf_{o}")),
    }


MAP = {
    "Hips": (("Hips", "Spine1"), ("RightLeg", "LeftLeg"), ("H:pelvis", "H:spine_01"), ("H:thigh_r", "H:thigh_l")),
    "Spine1": (("Spine1", "Spine2"), ("RightLeg", "LeftLeg"), ("H:spine_01", "H:spine_02"), ("H:thigh_r", "H:thigh_l")),
    "Spine2": (("Spine2", "Chest"), ("RightShoulder", "LeftShoulder"), ("H:spine_02", "H:spine_03"), ("H:clavicle_r", "H:clavicle_l")),
    "Chest": (("Chest", "Neck1"), ("RightShoulder", "LeftShoulder"), ("H:spine_03", "H:neck_01"), ("H:clavicle_r", "H:clavicle_l")),
    "Neck1": (("Neck1", "Head"), ("RightShoulder", "LeftShoulder"), ("H:neck_01", "H:head"), ("H:clavicle_r", "H:clavicle_l")),
    "Head": (("RightEye", "LeftEye"), ("Head", "EYES"), ("H:clavicle_r", "H:clavicle_l"), ("H:head", "EYES")),
}
MAP.update(side("Left", "l"))
MAP.update(side("Right", "r"))


def our_to_soma(our, tag, names, parents, ref_local, scale):
    """Our pose (tag "start"/"end" of our_poses.py's npz) as SOMA local transforms [J, 7], in SOMA model space."""
    on = list(our["names"])
    ref_pos, ref_rot = soma_fk(ref_local, parents)
    rp = {n: ref_pos[i] for i, n in enumerate(names)}
    rp["EYES"] = (rp["LeftEye"] + rp["RightEye"]) * 0.5
    e_soma = rp["EYES"] - rp["Head"]
    hd = our[tag + "_head"]
    tl = our[tag + "_tail"]
    hi = on.index("head")
    rot_h = our[tag + "_mat"][hi][:3, :3] @ np.linalg.inv(our["rest_mat"][hi][:3, :3])
    e_ours = rot_h @ np.array([e_soma[0], -e_soma[2], e_soma[1]])   # (SOMA's rest eye offset, in our rest, posed)

    def pt(k):
        if k == "EYES":
            return to_soma(hd[hi] + e_ours) / scale
        b = on.index(k[2:])
        return to_soma((hd if k[0] == "H" else tl)[b]) / scale

    world = [None] * len(names)
    for j, n in enumerate(names):
        if n in MAP:
            (pa, pb), (sa, sb), (oa, ob), (qa, qb) = MAP[n]
            bt = basis(pt(ob) - pt(oa), pt(qb) - pt(qa))
            br = basis(rp[pb] - rp[pa], rp[sb] - rp[sa])
            world[j] = R.from_matrix(bt @ br.T) * ref_rot[j]
        else:
            world[j] = (world[parents[j]] if parents[j] >= 0 else R.identity()) * R.from_quat(ref_local[j, 3:7])
    out = ref_local.copy()
    for j in range(len(names)):
        loc = world[j] if parents[j] < 0 else world[parents[j]].inv() * world[j]
        out[j, 3:7] = loc.as_quat()
    out[0, :3] = to_soma(hd[on.index("pelvis")]) / scale
    return out


def main():
    wp.init()
    wp.set_device("cpu")
    skel = load_skeleton_from_usd(get_asset_file("human", "soma_base_skel_minimal_no_root.usd"), SOMA_SKELETON_PRIM_PATH)
    names = list(skel.joint_names) if hasattr(skel, "joint_names") else [skel.joint_name(i) for i in range(skel.num_joints)]
    parents = skel.parent_indices.numpy()
    ref = skel.reference_local_transforms.numpy()
    our = np.load(OUT / f"{POSES}.npz")
    scale = float(our["rest_head"][list(our["names"]).index("pelvis")][2]) / soma_fk(ref, parents)[0][0][1]
    to_rt = SpaceConverter(FacingDirectionType.MUJOCO).convert_transform(wp.transform_identity())
    poses = {}
    for tag in ("start", "end"):
        loc = our_to_soma(our, tag, names, parents, ref, scale)
        rt = loc.copy()                                       # (the root into runtime space, Z up, as the engine wants)
        root = wp.transform(wp.vec3(*loc[0, :3]), wp.quat(*loc[0, 3:7]))
        r2 = wp.transform_multiply(to_rt, root)
        rt[0, :3] = np.array(wp.transform_get_translation(r2))
        rt[0, 3:7] = np.array(wp.transform_get_rotation(r2))
        poses[tag] = (loc, rt)
    np.savez(OUT / f"{NAME}_ends.npz", names=np.array(names), parents=parents, reference=ref, scale=scale,
             start=poses["start"][1], end=poses["end"][1])
    eng = MotionBricksSOMAEngine(SOMA_N1_FP16_ONNX_PATH, model_to_runtime=to_rt, bake_cuda_graph=False)
    ctx_tok = eng.create_input(skel)
    tgt_tok = eng.create_input(skel)
    out = eng.create_output(skel)
    ctx = wp.array(np.repeat(poses["start"][1][None], 4, axis=0).astype(np.float32), dtype=wp.transform, device="cpu")
    tgt = wp.array(poses["end"][1][None].astype(np.float32), dtype=wp.transform, device="cpu")
    ctx_tok.update_from_poses(ctx)
    tgt_tok.update_from_poses(tgt)
    cfg = MotionBricksInferenceConfig(allowed_token_counts=TOKENS) if TOKENS else MotionBricksInferenceConfig()
    np.random.seed(SEED)
    t = time.perf_counter()
    eng.generate_animation(ctx_tok, tgt_tok, out, config=cfg)
    frames = out.num_frames
    print("SITDOWN %d frames (%.2f s) in %.0f ms; scale %.3f" % (frames, frames / 30.0, (time.perf_counter() - t) * 1000, scale))
    np.savez(OUT / f"{NAME}_mb.npz", names=np.array(names), parents=parents, poses=out.poses[:frames].numpy(),
             contacts=out.foot_contacts[:frames].numpy(), reference=ref, context=ctx.numpy(), target=tgt.numpy())
    # (the two ends alone as a 2-frame "motion", for the round trip back onto our rig)
    np.savez(OUT / f"{NAME}_ends_motion.npz", names=np.array(names), parents=parents, reference=ref,
             poses=np.stack([poses["start"][1], poses["end"][1]]).astype(np.float32), contacts=np.zeros((2, 4)))


if __name__ == "__main__":
    main()
