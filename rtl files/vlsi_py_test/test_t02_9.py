
import subprocess
import sys
import tempfile
from pathlib import Path

# Find the directory containing this test file
folder = Path(__file__).resolve().parent

load_script = folder / "load.py"
hex_file = folder / "tb_imem.hex"

# Expected frame for the three instructions
expected = bytes.fromhex(
    "55 AA 03 00 "
    "93 00 50 00 "
    "13 01 A0 00 "
    "B3 81 20 00 "
    "EB"
)

def test_t02_9():

    with tempfile.TemporaryDirectory() as temp:

        output_file = Path(temp) / "out.bin"

        # Run the actual load.py in dry-run mode
        result = subprocess.run(
            [
                sys.executable,
                str(load_script),
                "DUMMY",
                str(hex_file),
                "--dry-run",
                str(output_file)
            ],
            capture_output=True,
            text=True
        )

        print(result.stdout)

        # Check whether the script executed successfully
        assert result.returncode == 0, result.stderr

        # Check whether the output file was generated
        assert output_file.exists(), "out.bin was not generated"

        actual = output_file.read_bytes()

        # Compare the complete generated frame
        assert actual == expected, (
            f"Frame mismatch!\n"
            f"Expected: {expected.hex(' ')}\n"
            f"Actual:   {actual.hex(' ')}"
        )

        print("T02-9 PASS")


if __name__ == "__main__":
    test_t02_9()
