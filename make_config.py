import os
from Crypto.Cipher import AES
from Crypto.Util.Padding import pad

AES_KEY = b"114514Aes9810Key"
MAGIC = b"hctf"
FILLER4 = bytes([0x11, 0x45, 0x14, 0x11])
FILLER8 = bytes([0x11, 0x45, 0x14, 0x11, 0x45, 0x14, 0x11, 0x45])


def aes128_cbc_encrypt(plaintext: bytes, key: bytes):
    """返回 (iv, ciphertext)，key 必须 16 字节"""
    if len(key) != 16:
        raise ValueError(f"AES-128 密钥必须 16 字节，当前 {len(key)} 字节")

    iv = os.urandom(16)

    padded = pad(plaintext, AES.block_size)

    cipher = AES.new(key, AES.MODE_CBC, iv=iv)
    ciphertext = cipher.encrypt(padded)

    return iv, ciphertext


def make_config_dat(jpg_bytes: bytes, key: bytes) -> bytes:
    iv, ct = aes128_cbc_encrypt(jpg_bytes, key)
    return MAGIC + FILLER4 + iv + FILLER8 + ct


if __name__ == "__main__":
    with open("wallpaper.jpg", "rb") as f:
        img = f.read()

    config = make_config_dat(img, AES_KEY)
    with open("config.dat", "wb") as f:
        f.write(config)

    print(
        f"原文 {len(img)} 字节 -> config.dat {len(config)} 字节 "
        f"(头部 32 字节 + 密文 {len(config) - 32} 字节)"
    )
