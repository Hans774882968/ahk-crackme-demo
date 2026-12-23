# distutils: language = c
# cython: c_string_type=unicode, c_string_encoding=utf8

from libc.stdint cimport uint8_t
from libc.string cimport memcpy

cdef extern from "aes.h":
    cdef struct AES_ctx:
        uint8_t RoundKey[176]  # AES128 的 keyExpSize 是 176
        uint8_t Iv[16]

    void AES_init_ctx_iv(AES_ctx* ctx, const uint8_t* key, const uint8_t* iv)
    void AES_CBC_encrypt_buffer(AES_ctx* ctx, uint8_t* buf, size_t length)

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
