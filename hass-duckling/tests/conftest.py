"""Import the integration's pure modules (`client`, `times`) without Home
Assistant: its `__init__` imports HA, so they load as part of a stand-in
package instead."""

import sys
import types
from pathlib import Path

PKG_DIR = Path(__file__).resolve().parent.parent / "custom_components" / "duckling"

package = types.ModuleType("duckling")
package.__path__ = [str(PKG_DIR)]
sys.modules["duckling"] = package
