"""R11-D05 regression: no aliases or extra reference directory in package mode."""
from pathlib import Path
import subprocess
import sys

def test_clean_package_phase_call():
    root = Path(__file__).resolve().parents[2]
    code = f"import sys; sys.path.insert(0, {str(root)!r})\n" + """
from reference.r9_ledger import Ledger, Leg
from reference.r9_phase_certificate import Ledger as PhaseLedger
from reference.r10_replay import Checkpoint
from reference.r10_phase import Branch, Limits, certify_replay
assert PhaseLedger is Ledger
assert 'r9_ledger' not in sys.modules
s = Checkpoint(Ledger(100,100,0,110,1,(Leg('B',1,90),)),frozenset({'B'}))
assert certify_replay(s,(Branch((),()),),Limits(2,2,600,2,2,2),
                      peak=110,margin=lambda _:True) == 'CONSISTENT_DECLARED_REPLAY'
"""
    result = subprocess.run([sys.executable,"-I","-c",code],capture_output=True,text=True,timeout=10)
    assert result.returncode == 0, result.stderr

def test_legacy_namespace():
    root = Path(__file__).resolve().parents[2] / "reference"
    code = f"import sys; sys.path.insert(0, {str(root)!r})\n" + """
from r9_ledger import Ledger
from r9_phase_certificate import Ledger as PhaseLedger
assert Ledger is PhaseLedger
"""
    result = subprocess.run([sys.executable,"-I","-c",code],capture_output=True,text=True,timeout=10)
    assert result.returncode == 0, result.stderr
