"""PES 2021 save file crypter (Python port of pesXdecrypter's crypt.c)."""
import struct
import sys
import numpy as np

MASTER_KEY_PES21 = bytes([
    0x90, 0x61, 0xD8, 0x66, 0x43, 0x77, 0x24, 0xF8,
    0x92, 0xBA, 0xB8, 0x71, 0x21, 0xC7, 0x60, 0x63,
    0xF0, 0x91, 0x9A, 0x7D, 0xED, 0x47, 0x80, 0xDE,
    0x51, 0xF5, 0xDD, 0xD1, 0x08, 0xFE, 0x32, 0x84,
    0xF5, 0x09, 0x92, 0x00, 0xB2, 0x3E, 0x88, 0x9F,
    0xEB, 0x24, 0x43, 0x05, 0x58, 0x76, 0x00, 0x22,
    0x9B, 0xFE, 0xEC, 0xF6, 0x50, 0x00, 0x29, 0xD3,
    0x42, 0x75, 0x50, 0xB9, 0xEC, 0xD2, 0xF6, 0x75,
])

ENC_HEADER_SIZE = 320
FILE_HEADER_SIZE = 64 + 16 + 64 + 32 + 32  # PES18+ adds gameVersionString

M32 = np.uint64(0xFFFFFFFF)


def _rol(a, s):
    return ((a << np.uint64(s)) | (a >> np.uint64(32 - s))) & M32


def _ror(a, s):
    return ((a >> np.uint64(s)) | (a << np.uint64(32 - s))) & M32


def _mt_stream(key64, n):
    bg = np.random.MT19937(0)
    bg._legacy_seeding(np.frombuffer(key64, dtype='<u4'))
    return bg.random_raw(n).astype(np.uint64)


def crypt_stream(key64, data):
    """Symmetric: same call encrypts and decrypts."""
    length = len(data)
    nwords = length // 4
    tail = length & 3
    nkeys = nwords + (1 if tail else 0)
    g = _mt_stream(key64, nkeys + 4)

    keys = np.empty(nkeys, dtype=np.uint64)
    # first four words: simulate the rotating state directly
    c0, c1, c2, c3 = (int(x) for x in g[:4])
    rol = lambda a, s: ((a << s) | (a >> (32 - s))) & 0xFFFFFFFF
    ror = lambda a, s: ((a >> s) | (a << (32 - s))) & 0xFFFFFFFF
    for i in range(min(4, nkeys)):
        c4 = int(g[4 + i])
        keys[i] = c4 ^ c3 ^ c2 ^ c1 ^ c0
        c0, c1, c2, c3 = ror(c1, 15), rol(c2, 11), rol(c3, 7), ror(c4, 13)
    if nkeys > 4:
        i = np.arange(4, nkeys)
        keys[4:] = (g[i + 4] ^ _ror(g[i + 3], 13) ^ _ror(g[i + 2], 6)
                    ^ _rol(g[i + 1], 5) ^ _ror(g[i], 10))

    out = bytearray(length)
    words = np.frombuffer(bytes(data[:nwords * 4]), dtype='<u4').astype(np.uint64)
    out[:nwords * 4] = (words ^ keys[:nwords]).astype('<u4').tobytes()
    if tail:
        rest = int.from_bytes(bytes(data[nwords * 4:]) + b'\0' * (4 - tail), 'little')
        rest ^= int(keys[nwords])
        out[nwords * 4:] = rest.to_bytes(4, 'little')[:tail]
    return bytes(out)


def _reverse_longs(b):
    return b''.join(b[i * 8:i * 8 + 8][::-1] for i in range(8))


def _xor_repeating(out, inp):
    out = bytearray(out)
    for i, v in enumerate(inp):
        out[i & 63] ^= v
    return bytes(out)


def _xor_long(key, param):
    p = param.to_bytes(8, 'little')
    return bytes(key[i] ^ p[i & 7] for i in range(64))


def _crypt_header(inp, master):
    header_key = _xor_repeating(inp[256:320], _reverse_longs(master))
    out = bytearray(crypt_stream(header_key, inp[:ENC_HEADER_SIZE]))
    out[256:320] = inp[256:320]
    return bytes(out)


def _rolling_key(enc_header):
    return _xor_repeating(enc_header[:64], enc_header[64:320])


def decrypt(raw, master=MASTER_KEY_PES21):
    enc_header = _crypt_header(raw[:ENC_HEADER_SIZE], master)
    rk = _rolling_key(enc_header)
    pos = ENC_HEADER_SIZE
    file_header = crypt_stream(_xor_long(rk, FILE_HEADER_SIZE), raw[pos:pos + FILE_HEADER_SIZE])
    pos += FILE_HEADER_SIZE
    data_size, logo_size, desc_size, serial_len = struct.unpack_from('<4I', file_header, 64)

    parts = {}
    for name, size, param in (('description', desc_size, 0), ('logo', logo_size, 1),
                              ('data', data_size, 2), ('serial', serial_len * 2, 3)):
        parts[name] = crypt_stream(_xor_long(rk, param), raw[pos:pos + size])
        pos += size
    if pos != len(raw):
        raise ValueError(f'size mismatch: parsed {pos} bytes, file has {len(raw)}')
    return {'enc_header': enc_header, 'file_header': file_header, **parts}


def encrypt(d, master=MASTER_KEY_PES21):
    fh = bytearray(d['file_header'])
    struct.pack_into('<4I', fh, 64, len(d['data']), len(d['logo']),
                     len(d['description']), len(d['serial']) // 2)
    rk = _rolling_key(d['enc_header'])
    out = [_crypt_header(d['enc_header'], master),
           crypt_stream(_xor_long(rk, FILE_HEADER_SIZE), bytes(fh))]
    for name, param in (('description', 0), ('logo', 1), ('data', 2), ('serial', 3)):
        out.append(crypt_stream(_xor_long(rk, param), d[name]))
    return b''.join(out)


if __name__ == '__main__':
    raw = open(sys.argv[1], 'rb').read()
    d = decrypt(raw)
    print('type:', d['file_header'][144:176].split(b'\0')[0])
    print('version:', d['file_header'][176:208].split(b'\0')[0])
    print('data size:', len(d['data']), 'serial:', d['serial'][:64])
    re = encrypt(d)
    print('round-trip identical:', re == raw)
