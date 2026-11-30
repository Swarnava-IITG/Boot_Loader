import argparse
import struct

def build_frame(hex_file:str):
    words=[]

    with open(hex_file, "r") as f:
        for line_num, raw_line in enumerate(f, start=1):
            line = raw_line.split("#")[0].split("//")[0].strip()
            if not line:
                continue

            val = int(line, 16)
            if not(0 <= val <= 0xFFFFFFFF):
                raise ValueError(f"Line {line_num}: Value {val} out of range (0 to 0xFFFFFFFF)")
            words.append(val)

    while len(words) > 1 and words[-1] == 0:
        words.pop()

    len_words = len(words)
    if not(1 <= len_words <= 4096):
        raise ValueError(f"Program length {len(words)} out of range (0 to 4096)")

    payload = b"".join(struct.pack("<I", w) for w in words)
    checksum = sum(payload) & 0xFF
    header = b"\x55\xAA" + struct.pack("<H", len_words)
    frame = header + payload + bytes([checksum])
    return frame, len_words, checksum


def main():
    parser = argparse.ArgumentParser(description="Bootloader script")

    parser.add_argument("port", type=str, help="Port to use for bootloading")
    parser.add_argument("hex_file", type=str, help="Hex file to be flashed")

    parser.add_argument(
        "-b",
        "--baud",
        type=int,
        default=115200,
        help="Baud rate for the serial connection (default: 115200)",
    )

    parser.add_argument(
        "-d",
        "--dry-run",
        type=str,
        default=None,
        help="Save the packed bytes instead of transmitting over Serial",
    )

    args = parser.parse_args()

    frame, len_words, checksum = build_frame(args.hex_file)
    print(f"Loaded {len_words} words ({len(frame)} bytes), checksum: 0x{checksum:02X}")

    if args.dry_run is not None:
        with open(args.dry_run, "wb") as out_f:
            out_f.write(frame)
    else:
        try:
            import serial
        except ImportError:
            print("pyserial is not installed. Please install it using 'pip install pyserial'")
            return
        
        with serial.Serial(args.port, baudrate=args.baud, bytesize=serial.EIGHTBITS,
                       parity=serial.PARITY_NONE, stopbits=serial.STOPBITS_ONE, timeout=2.0) as ser:
            ser.write(frame)
            ser.flush()

if __name__ == "__main__":
    main()