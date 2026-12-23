# distutils: language = c
# cython: c_string_type=unicode, c_string_encoding=utf8

from libc.stdint cimport uint8_t
from libc.string cimport memcpy, memcmp

cdef extern from "aes.h":
    cdef struct AES_ctx:
        uint8_t RoundKey[176]  # AES128 的 keyExpSize 是 176
        uint8_t Iv[16]

    void AES_init_ctx_iv(AES_ctx* ctx, const uint8_t* key, const uint8_t* iv)
    void AES_CBC_encrypt_buffer(AES_ctx* ctx, uint8_t* buf, size_t length)
    void AES_CBC_decrypt_buffer(AES_ctx* ctx, uint8_t* buf, size_t length)

# 导出给 AHK DllCall 使用的 C 函数
# 签名: int aes_cbc_encrypt(unsigned char* data, int data_len, unsigned char* key, unsigned char* iv, unsigned char* out)
cdef public api int aes_cbc_encrypt(uint8_t* data, int data_len, uint8_t* key, uint8_t* iv, uint8_t* out):
    if data_len <= 0 or data_len % 16 != 0:
        return -1  # 错误：长度必须是 16 的倍数 (AHK 端需提前完成 PKCS7 填充)

    cdef AES_ctx ctx
    
    AES_init_ctx_iv(&ctx, key, iv)
    
    # tiny-AES-C 的加密是原地(in-place)修改缓冲区的。
    # 为了不污染原始输入 data，我们先将其复制到输出缓冲区 out，然后对 out 进行原地加密。
    memcpy(out, data, data_len)
    
    AES_CBC_encrypt_buffer(&ctx, out, data_len)
    
    return data_len

# 解密 config.dat
#   config_data  : 完整的 config.dat 内容
#   config_len   : 上面 buffer 的总字节数
#   key          : 16 字节 AES-128 密钥
#   out          : 调用方预分配的输出 buffer
#   out_cap      : out buffer 容量（字节）
#
#   返回：>= 0  明文长度（已去 PKCS7 填充）
#         < 0   错误码：
#           -1  文件太小
#           -2  magic 不对
#           -3  密文长度非法（不是 16 的倍数）
#           -4  out buffer 容量不足
#           -5  PKCS7 填充非法
cdef public api int config_decrypt(uint8_t* config_data, int config_len,
                                   uint8_t* key, uint8_t* out, int out_cap):
    # 最小长度：hctf(4) + filler4(4) + iv(16) + filler8(8) + 一个 16 字节密文块
    if config_len < 4 + 4 + 16 + 8 + 16:
        return -1

    # 检查 magic
    if memcmp(config_data, b"hctf", 4) != 0:
        return -2

    cdef int ct_len = config_len - 32
    if ct_len % 16 != 0:
        return -3

    if ct_len > out_cap:
        return -4

    cdef uint8_t* iv = config_data + 8          # 跳过 hctf + filler4
    cdef uint8_t* ct = config_data + 32         # 跳过 hctf + filler4 + iv + filler8

    # 把密文复制到输出 buffer，然后原地解密
    memcpy(out, ct, ct_len)

    cdef AES_ctx ctx
    AES_init_ctx_iv(&ctx, key, iv)
    AES_CBC_decrypt_buffer(&ctx, out, ct_len)

    # PKCS7 去填充
    cdef int pad_len = out[ct_len - 1]
    if pad_len < 1 or pad_len > 16 or pad_len > ct_len:
        return -5

    cdef int i
    for i in range(pad_len):
        if out[ct_len - 1 - i] != pad_len:
            return -5

    return ct_len - pad_len
