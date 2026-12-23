import base64
import xxtea
from Crypto.Cipher import AES
from Crypto.Util.Padding import pad

SALT = "|hans7_Salt_2026|"
XXTEA_KEY = b"114514Tea1919Key"
AES_KEY = b"1919Aes114514Key"
AES_IV = b"1919810Aes1145Iv"


def generate_serial(username: str) -> str:
    """生成序列号主流程"""
    salted_user = (username + SALT).encode("utf-8")
    enc_res1 = xxtea.encrypt(salted_user, XXTEA_KEY)
    enc_res1_b64 = base64.b64encode(enc_res1).decode("utf-8")
    enc_res_part1 = enc_res1_b64[:3] + enc_res1_b64[-3:]
    print(
        f"[dbg] after XXTEA: {enc_res1} {enc_res1.hex()} {base64.b64encode(enc_res1).decode('utf-8')}"
    )
    cipher = AES.new(AES_KEY, AES.MODE_CBC, AES_IV)
    enc_res2 = cipher.encrypt(pad(enc_res1, AES.block_size))
    enc_res2_b64 = base64.b64encode(enc_res2).decode("utf-8")
    serial = enc_res_part1 + '-' + enc_res2_b64
    return serial


if __name__ == "__main__":
    user = input("请输入用户名: ").strip()
    if not user:
        print("用户名不能为空")
    else:
        serial = generate_serial(user)
        print(f"\n生成的合法序列号:\n{serial}")
        print("\n请将此序列号复制到 AHK 程序的'序列号'框中进行验证。")
