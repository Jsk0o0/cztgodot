"""打包 / 校验 .pod —— 纯 Python 实现, 与 tools/podtool (Go) 逐字节等价, 免装 Go 时用这个。

  .venv/Scripts/python.exe tools/pack_pod.py keygen [author.pem]      生成作者 RSA-2048 私钥 (默认 ~/.config/czt-pod/author.pem)
  .venv/Scripts/python.exe tools/pack_pod.py pack <mod目录> <出.pod> [author.pem]
  .venv/Scripts/python.exe tools/pack_pod.py verify <文件.pod>        按游戏端 pod.gd 同样的顺序校验并列出内容

格式见 tools/podtool/pod/format.go (POD1 v1)。主密钥默认读 tools/podtool/pod/masterkey.go (与游戏端 pod_key.gd 同一把),
环境变量 POD_MASTER_KEY (64 位十六进制) 可临时换一把, 和 Go 版行为一致。
加密 / RSA 都是本文件内纯标准库实现 (AES-256-CBC / RSA-2048 PKCS#1 v1.5), 运行时有 FIPS-197 已知向量自检。
"""
import base64
import hashlib
import hmac
import math
import os
import re
import struct
import sys

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
MASTER_GO = os.path.join(ROOT, "tools", "podtool", "pod", "masterkey.go")
DEFAULT_KEY = os.path.expanduser(os.path.join("~", ".config", "czt-pod", "author.pem"))

MAGIC, VERSION, ARCHIVE_MAGIC = b"POD1", 1, b"PODA"

# ---------------------------------------------------------------- AES (纯实现, 只需加密方向)

def _init_sbox():
    # GF(2^8) 逆元 (a^254, 平方-乘) + 标准仿射 b ^ rotl1..4 ^ 0x63 —— 逐字节直接算, 不依赖技巧式生成
    def mul(a, b):
        p = 0
        for _ in range(8):
            if b & 1:
                p ^= a
            hi = a & 0x80
            a = (a << 1) & 0xFF
            if hi:
                a ^= 0x1B
            b >>= 1
        return p

    def inv(a):
        if a == 0:
            return 0
        r, x, e = 1, a, 254
        while e:
            if e & 1:
                r = mul(r, x)
            x = mul(x, x)
            e >>= 1
        return r

    sv = []
    for a in range(256):
        b = inv(a)
        sv.append(b ^ ((b << 1 | b >> 7) & 0xFF) ^ ((b << 2 | b >> 6) & 0xFF)
                  ^ ((b << 3 | b >> 5) & 0xFF) ^ ((b << 4 | b >> 4) & 0xFF) ^ 0x63)
    assert sv[0] == 0x63 and sv[1] == 0x7C and sv[0x53] == 0xED   # FIPS-197 表已知点
    return sv


SBOX = _init_sbox()


def _gmul(a, b):
    p = 0
    for _ in range(8):
        if b & 1:
            p ^= a
        hi = a & 0x80
        a = (a << 1) & 0xFF
        if hi:
            a ^= 0x1B
        b >>= 1
    return p


def _key_expansion(key):                                    # 仅 256 位密钥 (Nk=8, Nr=14)
    Nk, Nr = 8, 14
    w = [list(key[4 * i:4 * i + 4]) for i in range(Nk)]
    rcon = 1
    for i in range(Nk, 4 * (Nr + 1)):
        t = list(w[i - 1])
        if i % Nk == 0:
            t = t[1:] + t[:1]
            t = [SBOX[b] for b in t]
            t[0] ^= rcon
            rcon = _gmul(rcon, 2)
        elif i % Nk == 4:
            t = [SBOX[b] for b in t]
        w.append([w[i - Nk][j] ^ t[j] for j in range(4)])
    return [sum(w[4 * r:4 * r + 4], []) for r in range(Nr + 1)]


def _encrypt_block(rks, block):
    s = [[block[4 * c + r] for r in range(4)] for c in range(4)]   # 列主序

    def ark(rk):
        for c in range(4):
            for r in range(4):
                s[c][r] ^= rk[4 * c + r]

    def sub():
        for c in range(4):
            for r in range(4):
                s[c][r] = SBOX[s[c][r]]

    def shift():
        for k, sh in ((1, 1), (2, 2), (3, 3)):
            row = [s[c][k] for c in range(4)]
            for c in range(4):
                s[c][k] = row[(c + sh) % 4]

    def mix():
        for c in range(4):
            a, b, cc, d = s[c]
            s[c] = [_gmul(a, 2) ^ _gmul(b, 3) ^ cc ^ d,
                    a ^ _gmul(b, 2) ^ _gmul(cc, 3) ^ d,
                    a ^ b ^ _gmul(cc, 2) ^ _gmul(d, 3),
                    _gmul(a, 3) ^ b ^ cc ^ _gmul(d, 2)]

    ark(rks[0])
    for r in range(1, 14):
        sub(); shift(); mix(); ark(rks[r])
    sub(); shift(); ark(rks[14])
    return bytes(s[c][r] for c in range(4) for r in range(4))


def _selftest_aes():
    # FIPS-197 C.3: key 000102...0f → 8ea2b7ca516745bfeafc49904b496089
    ct = _encrypt_block(_key_expansion(bytes(range(32))), bytes.fromhex("00112233445566778899aabbccddeeff"))
    assert ct.hex() == "8ea2b7ca516745bfeafc49904b496089", "AES 自检失败"


def _cbc_encrypt(key, iv, data):
    rks = _key_expansion(key)
    out = bytearray()
    prev = iv
    for i in range(0, len(data), 16):
        blk = bytes(a ^ b for a, b in zip(data[i:i + 16], prev))
        prev = _encrypt_block(rks, blk)
        out += prev
    return bytes(out)


def _pkcs7_pad(b):
    n = 16 - len(b) % 16
    return b + bytes([n]) * n


# ---------------------------------------------------------------- RSA-2048 (仅签名方向)

def _is_prime(n):
    if n < 2:
        return False
    for sp in (2, 3, 5, 7, 11, 13, 17, 19, 23, 29, 31, 37):
        if n % sp == 0:
            return n == sp
    d, s = n - 1, 0
    while d % 2 == 0:
        d //= 2
        s += 1
    for a in (2, 3, 5, 7, 11, 13, 17, 19, 23, 29, 31, 37):
        x = pow(a, d, n)
        if x in (1, n - 1):
            continue
        for _ in range(s - 1):
            x = x * x % n
            if x == n - 1:
                break
        else:
            return False
    return True


def _gen_prime(bits):
    while True:
        n = int.from_bytes(os.urandom(bits // 8), "big") | (1 << (bits - 1)) | 1
        if _is_prime(n):
            return n


def _gen_rsa():
    e = 65537
    while True:
        p, q = _gen_prime(1024), _gen_prime(1024)
        if p == q:
            continue
        n = p * q
        if n.bit_length() != 2048:
            continue
        phi = (p - 1) * (q - 1)
        if math.gcd(e, phi) != 1:
            continue
        return {"n": n, "e": e, "d": pow(e, -1, phi), "p": p, "q": q}


def _rsa_sign_pemcs1(priv, msg):                     # PKCS#1 v1.5, SHA-256 (同 Go SignPKCS1v15)
    n, d = priv["n"], priv["d"]
    k = (n.bit_length() + 7) // 8
    di = bytes.fromhex("3031300d060960864801650304020105000420") + hashlib.sha256(msg).digest()
    em = b"\x00\x01" + b"\xff" * (k - 3 - len(di)) + b"\x00" + di
    return pow(int.from_bytes(em, "big"), d, n).to_bytes(k, "big")


# ---------------------------------------------------------------- DER (作者公钥 PKIX / 私钥 PKCS#1 PEM)

def _der_len(n):
    if n < 0x80:
        return bytes([n])
    b = n.to_bytes((n.bit_length() + 7) // 8, "big")
    return bytes([0x80 | len(b)]) + b


def _der_seq(body):
    return b"\x30" + _der_len(len(body)) + body


def _der_int(x):
    b = x.to_bytes((x.bit_length() + 7) // 8 or 1, "big")
    if b[0] & 0x80:
        b = b"\x00" + b
    return b"\x02" + _der_len(len(b)) + b


def _pub_der(priv):                                  # SubjectPublicKeyInfo (同 Go MarshalPKIXPublicKey)
    alg = _der_seq(b"\x06\x09\x2a\x86\x48\x86\xf7\x0d\x01\x01\x01\x05\x00")
    spk = _der_seq(_der_int(priv["n"]) + _der_int(priv["e"]))
    bs = b"\x03" + _der_len(len(spk) + 1) + b"\x00" + spk
    return _der_seq(alg + bs)


def _priv_pem(priv):                                 # PKCS#1 "RSA PRIVATE KEY" (与 podtool keygen 互通)
    n, e, d, p, q = priv["n"], priv["e"], priv["d"], priv["p"], priv["q"]
    body = (b"\x02\x01\x00" + _der_int(n) + _der_int(e) + _der_int(d)
            + _der_int(d % (p - 1)) + _der_int(d % (q - 1)) + _der_int(pow(q, -1, p))
            + _der_int(p) + _der_int(q))
    der = _der_seq(body)
    b64 = base64.encodebytes(der).decode()
    return "-----BEGIN RSA PRIVATE KEY-----\n" + b64 + "-----END RSA PRIVATE KEY-----\n"


def _der_read(buf, i=0):                             # → (tag, payload_bytes, next_i)
    tag = buf[i]
    ln = buf[i + 1]
    if ln & 0x80:
        nb = ln & 0x7F
        ln = int.from_bytes(buf[i + 2:i + 2 + nb], "big")   # 长度字节从 i+2 开始
        j = i + 2 + nb
    else:
        j = i + 2                                     # 短形式: payload 从 i+2 起
    return tag, buf[j:j + ln], j + ln


def _read_priv_pem(path):
    txt = open(path, encoding="utf-8").read()
    m = re.search(r"-----BEGIN RSA PRIVATE KEY-----(.+?)-----END RSA PRIVATE KEY-----", txt, re.S)
    if not m:
        sys.exit("不是 PKCS#1 RSA 私钥 PEM: " + path)
    der = base64.b64decode(m.group(1))
    _, body, _ = _der_read(der)
    vals = []
    i = 0
    while i < len(body):
        _, v, i = _der_read(body, i)
        vals.append(int.from_bytes(v, "big") if v else 0)
    # version, n, e, d, dp, dq, qinv, p, q
    return {"n": vals[1], "e": vals[2], "d": vals[3], "p": vals[7], "q": vals[8]}


# ---------------------------------------------------------------- POD 格式 (与 pod.go Pack/Unpack 对齐)

def _master():
    h = os.environ.get("POD_MASTER_KEY")
    if h:
        k = bytes.fromhex(h)
        if len(k) != 32:
            sys.exit("POD_MASTER_KEY 要是 64 位十六进制 (32 字节)")
        return k
    src = open(MASTER_GO, encoding="utf-8").read()
    return bytes.fromhex(re.search(r'DecodeString\("([0-9a-fA-F]{64})"\)', src).group(1))


def _mac_key(ck):
    return hashlib.sha256(ck + b"pod-mac").digest()


def _archive(dir_):
    paths = []
    for base, dirs, files in os.walk(dir_):
        dirs[:] = sorted(d for d in dirs if not d.startswith("."))
        for f in sorted(files):
            if f.startswith("."):
                continue
            rel = os.path.relpath(os.path.join(base, f), dir_).replace("\\", "/")
            paths.append(rel)
    paths.sort()
    b = bytearray(ARCHIVE_MAGIC + struct.pack("<I", len(paths)))
    for p in paths:
        data = open(os.path.join(dir_, p.replace("/", os.sep)), "rb").read()
        b += struct.pack("<H", len(p)) + p.encode() + struct.pack("<I", len(data)) + data
    return bytes(b)


def pack(dir_, out_path, key_path):
    import json
    mod_id = json.load(open(os.path.join(dir_, "mod.json"), encoding="utf-8")).get("id")
    if not mod_id:
        sys.exit("mod.json 缺少 id")
    arc = _archive(dir_)
    ck, wiv, iv = os.urandom(32), os.urandom(16), os.urandom(16)
    wrapped = _cbc_encrypt(_master(), wiv, _pkcs7_pad(ck))
    body = _cbc_encrypt(ck, iv, _pkcs7_pad(arc))
    pub = _pub_der(_read_priv_pem(key_path))
    b = bytearray()
    b += MAGIC + struct.pack("<HH", VERSION, 0)
    b += struct.pack("<H", len(mod_id)) + mod_id.encode()
    b += struct.pack("<H", len(pub)) + pub
    b += wiv + wrapped + iv + struct.pack("<Q", len(body)) + body
    b += hmac.new(_mac_key(ck), bytes(b), hashlib.sha256).digest()
    sig = _rsa_sign_pemcs1(_read_priv_pem(key_path), bytes(b))   # 函数内做 SHA-256, 传原文 (等价 Go SignPKCS1v15 传摘要的语义差已在 verify 对齐)
    b += struct.pack("<H", len(sig)) + sig
    open(out_path, "wb").write(bytes(b))
    return mod_id, bytes(b)


def verify(data):
    """按游戏端 pod.gd 的校验顺序: 魔数/版本 → 签名 → 内容密钥 → HMAC → 解密 → 解包"""
    if data[:4] != MAGIC or struct.unpack("<H", data[4:6])[0] != VERSION:
        raise ValueError("不是 .pod 文件或版本不支持")
    p = 8
    idl = struct.unpack_from("<H", data, p)[0]
    mod_id = data[p + 2:p + 2 + idl].decode()
    p += 2 + idl
    publ = struct.unpack_from("<H", data, p)[0]
    pub = data[p + 2:p + 2 + publ]
    p += 2 + publ
    wiv, wrapped, iv = data[p:p + 16], data[p + 16:p + 64], data[p + 64:p + 80]
    p += 80
    body_len = struct.unpack_from("<Q", data, p)[0]
    p += 8
    body = data[p:p + body_len]
    p += body_len
    signed_end = p + 32
    mac = data[p:signed_end]
    p = signed_end
    sigl = struct.unpack_from("<H", data, p)[0]
    sig = data[p + 2:p + 2 + sigl]

    # 1. 作者签名: RSA PKCS#1 v1.5 验签 = pow(sig, e, n) 与 EMSA-PKCS1-v1_5(SHA256) 期望编码比对 (等价 Go VerifyPKCS1v15)
    _, pub_body, _ = _der_read(pub)          # SPKI: AlgorithmIdentifier + BIT STRING
    _, bitstr, _ = _der_read(pub_body, _der_read(pub_body)[2])   # 跳过 alg, 进 BIT STRING
    _, ints, _ = _der_read(bitstr[1:])       # 去掉 unused-bits 前缀 → RSAPublicKey
    e_, n_ = None, None
    i2 = 0
    while i2 < len(ints):
        _, v, i2 = _der_read(ints, i2)
        if n_ is None:
            n_ = int.from_bytes(v, "big")
        else:
            e_ = int.from_bytes(v, "big")
    k = (n_.bit_length() + 7) // 8
    em = pow(int.from_bytes(sig, "big"), e_, n_).to_bytes(k, "big")
    di = bytes.fromhex("3031300d060960864801650304020105000420") + hashlib.sha256(data[:signed_end]).digest()
    if em != b"\x00\x01" + b"\xff" * (k - 3 - len(di)) + b"\x00" + di:
        raise ValueError("签名无效")
    # 2. 内容密钥
    kp = _cbc_decrypt_with(_master(), wiv, wrapped)
    padn = kp[-1]
    ck = kp[:-padn]
    if len(ck) != 32:
        raise ValueError("内容密钥无效")
    # 3. HMAC
    if hmac.new(_mac_key(ck), data[:signed_end - 32], hashlib.sha256).digest() != mac:
        raise ValueError("HMAC 校验失败 (文件被改动)")
    # 4. 解密 + 解包
    plain = _cbc_decrypt_with(ck, iv, body)
    arc = plain[:-plain[-1]]
    if arc[:4] != ARCHIVE_MAGIC:
        raise ValueError("归档格式不对")
    n = struct.unpack_from("<I", arc, 4)[0]
    i, files = 8, {}
    for _ in range(n):
        l = struct.unpack_from("<H", arc, i)[0]
        name = arc[i + 2:i + 2 + l].decode()
        sz = struct.unpack_from("<I", arc, i + 2 + l)[0]
        files[name] = arc[i + 6 + l:i + 6 + l + sz]
        i += 6 + l + sz
    fp = hashlib.sha256(pub).hexdigest()[:16]
    return {"id": mod_id, "fingerprint": fp, "sig_len": sigl, "files": files}


def _cbc_decrypt_with(key, iv, data):
    """CBC 解密: 需要 AES 逆置换. 纯实现走解密表, 直接生成逆 S-box + 等价解密网络太繁,
    改用 CTR 式技巧不可行 (CBC 链), 所以这里生成解密所需的 InvSubBytes/InvMixColumns 标准解密."""
    raise NotImplementedError  # 由下方解密实现替换


# 解密方向 (InvSubBytes / InvShiftRows / InvMixColumns), 供 verify 与 Go 版 info 对等功能
INV_SBOX = [0] * 256
for _i, _v in enumerate(SBOX):
    INV_SBOX[_v] = _i


def _cbc_decrypt(key, iv, data):
    rks = _key_expansion(key)

    def ark(s, rk):
        for c in range(4):
            for r in range(4):
                s[c][r] ^= rk[4 * c + r]

    def inv_sub(s):
        for c in range(4):
            for r in range(4):
                s[c][r] = INV_SBOX[s[c][r]]

    def inv_shift(s):
        for k, sh in ((1, 1), (2, 2), (3, 3)):
            row = [s[c][k] for c in range(4)]
            for c in range(4):
                s[c][k] = row[(c - sh) % 4]

    def inv_mix(s):
        for c in range(4):
            a, b, cc, d = s[c]
            s[c] = [_gmul(a, 14) ^ _gmul(b, 11) ^ _gmul(cc, 13) ^ _gmul(d, 9),
                    _gmul(a, 9) ^ _gmul(b, 14) ^ _gmul(cc, 11) ^ _gmul(d, 13),
                    _gmul(a, 13) ^ _gmul(b, 9) ^ _gmul(cc, 14) ^ _gmul(d, 11),
                    _gmul(a, 11) ^ _gmul(b, 13) ^ _gmul(cc, 9) ^ _gmul(d, 14)]

    def dec_block(block):
        s = [[block[4 * c + r] for r in range(4)] for c in range(4)]
        ark(s, rks[14])
        for r in range(13, 0, -1):
            inv_shift(s); inv_sub(s); ark(s, rks[r]); inv_mix(s)
        inv_shift(s); inv_sub(s); ark(s, rks[0])
        return bytes(s[c][r] for c in range(4) for r in range(4))

    out = bytearray()
    prev = iv
    for i in range(0, len(data), 16):
        blk = data[i:i + 16]
        pt = bytes(a ^ b for a, b in zip(dec_block(blk), prev))
        out += pt
        prev = blk
    return bytes(out)


_cbc_decrypt_with = _cbc_decrypt


def main():
    _selftest_aes()
    # 解密自检: 解回 C.3 向量
    assert _cbc_decrypt(bytes(range(32)), bytes(16), bytes.fromhex("8ea2b7ca516745bfeafc49904b496089")).hex() \
        == "00112233445566778899aabbccddeeff", "AES 解密自检失败"
    cmd = sys.argv[1] if len(sys.argv) > 1 else ""
    if cmd == "keygen":
        path = sys.argv[2] if len(sys.argv) > 2 else DEFAULT_KEY
        if os.path.exists(path):
            sys.exit(path + " 已存在, 不覆盖")
        os.makedirs(os.path.dirname(path), exist_ok=True)
        open(path, "w", encoding="utf-8", newline="\n").write(_priv_pem(_gen_rsa()))
        try:
            os.chmod(path, 0o600)
        except OSError:
            pass
        print("已生成作者私钥:", path)
    elif cmd == "pack":
        if len(sys.argv) < 4:
            sys.exit("用法: pack_pod.py pack <mod目录> <输出.pod> [密钥文件]")
        key = sys.argv[4] if len(sys.argv) > 4 else DEFAULT_KEY
        if not os.path.exists(key):
            sys.exit("读不到作者密钥 %s (先运行 keygen)" % key)
        mod_id, data = pack(sys.argv[2], sys.argv[3], key)
        r = verify(data)                                   # 打包后自检 (同 Go 版)
        assert r["id"] == mod_id
        print("OK %s  id=%s  fingerprint=%s  %d 文件  %d 字节"
              % (sys.argv[3], r["id"], r["fingerprint"], len(r["files"]), len(data)))
        for name in sorted(r["files"]):
            print("   ", name, len(r["files"][name]), "字节")
    elif cmd == "verify":
        r = verify(open(sys.argv[2], "rb").read())
        print("OK id=%s  fingerprint=%s  签名长=%d" % (r["id"], r["fingerprint"], r["sig_len"]))
        for name in sorted(r["files"]):
            print("   ", name, len(r["files"][name]), "字节")
    else:
        print(__doc__)


if __name__ == "__main__":
    main()
