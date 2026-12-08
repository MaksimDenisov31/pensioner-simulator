"""Publish through Windows HTTPS; Git credentials stay in process memory."""
import subprocess
import sys
from pathlib import Path

if __name__ == '__main__':
    script = Path(__file__).with_suffix('.ps1')
    sys.exit(subprocess.call([
        'powershell.exe', '-NoProfile', '-ExecutionPolicy', 'Bypass',
        '-File', str(script), *sys.argv[1:]
    ], cwd=script.parent.parent))
