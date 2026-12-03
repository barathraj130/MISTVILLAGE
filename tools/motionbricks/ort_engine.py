"""MotionBricks' SOMA engine run on the CPU: ONNX Runtime in place of TensorRT, Warp on its CPU device.

NVIDIA's own input encoding, output decoding and endpoint correction are used unchanged; only the inference
engine underneath is swapped (it was TensorRT and CUDA only). Import this before motionbricks.model.*.
"""
import json
import sys
import types
from pathlib import Path
from types import MappingProxyType

import numpy as np
import warp as wp

MB = Path(__file__).resolve().parents[2] / "motionbricks_test" / "mb"   # (the MotionBricks clone, not in git: README)
sys.path.insert(0, str(MB))
class _Meta(type):                                    # (tensorrt is imported and read at module level, never used
    def __getattr__(cls, name):                       #  here: any name it asks for is a harmless stand-in class)
        if name.startswith("__"):
            raise AttributeError(name)
        return _Meta(name, (), {})


class _Any(metaclass=_Meta):
    pass


_trt = types.ModuleType("tensorrt")
_trt.__getattr__ = lambda name: _Meta(name, (), {})
sys.modules.setdefault("tensorrt", _trt)

import onnxruntime as ort  # noqa: E402

from motionbricks.inference import engine as ie  # noqa: E402
from motionbricks.inference.types import TensorMode, TensorSpec  # noqa: E402
from motionbricks.model import engine as me  # noqa: E402
from motionbricks.model import generation as gen  # noqa: E402

MANIFEST = MB / "motionbricks/assets/onnx/soma/soma_n1.json"


def _init(self, onnx_path, **_kw):
    wp.init()
    self._closed = False
    self._cuda_graph = None
    self._stream = None
    so = ort.SessionOptions()
    self._session = ort.InferenceSession(str(onnx_path), so, providers=["CPUExecutionProvider"])
    specs = []
    for s in json.loads(MANIFEST.read_text())["tensor_specs"]:
        specs.append(TensorSpec(s["name"], TensorMode(s["mode"]), tuple(s["shape"]), np.dtype(s["dtype"])))
    self._tensor_specs = MappingProxyType({s.name: s for s in specs})
    self._buffers = {s.name: wp.zeros(s.shape, dtype=wp.dtype_from_numpy(s.dtype), device="cpu") for s in specs}
    self.last_ms = 0.0


def _enqueue(self):
    import time
    wp.synchronize()
    feed = {s.name: self._buffers[s.name].numpy() for s in self._tensor_specs.values() if s.mode == TensorMode.INPUT}
    t = time.perf_counter()
    outs = self._session.run(None, feed)
    self.last_ms = (time.perf_counter() - t) * 1000.0
    for o, arr in zip(self._session.get_outputs(), outs):
        self._buffers[o.name].numpy()[...] = arr.reshape(self._buffers[o.name].shape)


class _NoTimer:
    def __init__(self, *_a):
        self.milliseconds = {}

    def stage(self, _name):
        import contextlib
        return contextlib.nullcontext()

    def read(self):
        pass


ie.InferenceEngine.__init__ = _init
ie.InferenceEngine.enqueue_async = _enqueue
ie.InferenceEngine.synchronize = lambda self: wp.synchronize()
ie.InferenceEngine.bake_cuda_graph = lambda self: None
ie.InferenceEngine.device = property(lambda self: wp.get_device("cpu"))
ie.InferenceEngine.stream = property(lambda self: None)
ie.InferenceEngine.close = lambda self: setattr(self, "_closed", True)
me.GenerationTimer = _NoTimer
gen.GenerationTimer = _NoTimer
