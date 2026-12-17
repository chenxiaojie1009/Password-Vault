"""Keep all mutable state next to the installation, independent of the launcher."""
import os
import sys

BASE_DIR = os.path.dirname(sys.executable if getattr(sys, "frozen", False)
                           else os.path.abspath(__file__))
