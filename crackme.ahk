#Requires AutoHotkey v2.0
#SingleInstance Force

CurrentToolVersion := "0.1.0"
;@Ahk2Exe-Let U_version = %A_PriorLine~U)^(.+"){1}(.+)".*$~$2%
;@Ahk2Exe-SetFileVersion %U_version%
;@Ahk2Exe-SetCompanyName hans7
;@Ahk2Exe-SetCopyright hans7
;@Ahk2Exe-SetDescription 一个简单的AHK Crackme
;@Ahk2Exe-SetProductVersion %U_version%
;@Ahk2Exe-SetProductName AHK Crackme Demo

XXTEA_DELTA := 0x9E3779B9
SALT := "|hans7_Salt_2026|"
XXTEA_KEY_STR := "114514Tea1919Key"
AES_KEY_STR := "1919Aes114514Key"
AES_IV_STR := "1919810Aes1145Iv"
DLL_PATH := A_ScriptDir "\utils.dll"
JPG_SAVE_PATH := "hans7_wallpaper.jpg"
CONFIG_DAT_PATH := A_ScriptDir . "\config.dat"
CONFIG_AES_KEY := "114514Aes9810Key"
SERIAL_INVALID_MSG := "序列号无效！"

if !DllCall("LoadLibrary", "Str", DLL_PATH, "Ptr") {
    MsgBox("加载 " DLL_PATH " 失败`n", "AHK Crackme - 错误", "Icon!")
    ExitApp
}

mainGui := Gui("+Resize", "AHK Crackme Demo")
mainGui.SetFont("s10", "Segoe UI")
mainGui.MarginX := 15
mainGui.MarginY := 15

mainGui.Add("Text", "w80", "用户名:")
editUser := mainGui.Add("Edit", "w400")

mainGui.Add("Text", "w80 y+15", "序列号:")
editSerial := mainGui.Add("Edit", "w400 r3")

btnVerify := mainGui.Add("Button", "w400 h35 y+15 Default", "注册")
btnVerify.OnEvent("Click", VerifySerial)

mainGui.Show()

VerifySerial(*) {
    username := Trim(editUser.Value, ' `t`n')
    serial := Trim(editSerial.Value, ' `t`n')
    if (username = "" || serial = "") {
        MsgBox("用户名和序列号不能为空", "AHK Crackme - 错误", "Icon!")
        return
    }

    try {
        saltedUserName := username . SALT
        dataBytes := StringToBytes(saltedUserName, "UTF-8")

        teaKey := StringToBytes(XXTEA_KEY_STR)
        dataBytesRes1 := XXTEA_Encrypt(dataBytes, teaKey)
        encRes1B64 := Base64Enc(dataBytesRes1)
        encResPart1 := SubStr(encRes1B64, 1, 3) . SubStr(encRes1B64, -3)

        serialParts := StrSplit(serial, "-")
        if (encResPart1 != serialParts[1]) {
            MsgBox(SERIAL_INVALID_MSG, "AHK Crackme - 失败", "Icon!")
            return
        }

        aesEncBytes := AES_Encrypt_By_DLL(dataBytesRes1, AES_KEY_STR, AES_IV_STR)
        encRes2B64 := Base64Enc(aesEncBytes)
        computedSerial := encResPart1 . "-" . encRes2B64

        ; 这里 = 不区分大小写，而我在这里期望区分大小写
        if (computedSerial == serial) {
            claimRewardResult := MsgBox("注册成功！恭喜你获得神秘礼品！你要现在领取吗？"
                , "AHK Crackme - 成功"
                , "OKCancel Iconi")

            if (claimRewardResult != "OK") {
                return
            }

            try {
                if !FileExist(JPG_SAVE_PATH) {
                    DecryptConfig(CONFIG_DAT_PATH, CONFIG_AES_KEY, JPG_SAVE_PATH)
                }
                Run(JPG_SAVE_PATH)
            } catch as e {
                MsgBox("壁纸解锁过程出错: " . e.Message, "AHK Crackme - 错误", "Icon!")
            }
        } else {
            MsgBox(SERIAL_INVALID_MSG, "AHK Crackme - 失败", "Icon!")
        }
    } catch as e {
        MsgBox("验证过程出错: " e.Message, "AHK Crackme - 错误", "Icon!")
    }
}

AES_Encrypt_By_DLL(dataBytes, keyStr, ivStr) {
    paddedData := PKCS7_Pad(dataBytes, 16)
    dataLen := paddedData.Length

    pData := Buffer(dataLen)
    pKey := Buffer(16)
    pIV := Buffer(16)
    pOut := Buffer(dataLen)

    loop dataLen {
        NumPut("UChar", paddedData[A_Index], pData, A_Index - 1)
    }
    loop 16 {
        NumPut("UChar", StringToBytes(keyStr, "UTF-8")[A_Index], pKey, A_Index - 1)
    }
    loop 16 {
        NumPut("UChar", StringToBytes(ivStr, "UTF-8")[A_Index], pIV, A_Index - 1)
    }
    retLen := DllCall(DLL_PATH "\aes_cbc_encrypt",
        "Ptr", pData, "Int", dataLen,
        "Ptr", pKey, "Ptr", pIV,
        "Ptr", pOut, "Int")

    if (retLen < 0) {
        throw Error("处理出错！")
    }
    res := []
    loop retLen {
        res.Push(NumGet(pOut, A_Index - 1, "UChar"))
    }
    return res
}

XXTEA_Encrypt(dataBytes, keyBytes) {
    padded := XXTEA_PKCS7Pad4Min8(dataBytes)

    n := padded.Length // 4
    v := []
    loop n {
        offset := (A_Index - 1) * 4
        v.Push(XXTEA_BytesToUInt32(padded, offset))
    }

    k := XXTEA_KeyToUInt32Array(keyBytes)

    XXTEA_EncryptInPlace(v, k)

    out := []
    for val in v {
        XXTEA_AppendUInt32(out, val)
    }
    return out
}

; 把 config.dat 解密到输出文件
;   cfgPath     : config.dat 路径
;   keyStr      : 16 字节密钥（字符串形式）
;   outPath     : 输出 jpg 路径
DecryptConfig(cfgPath, keyStr, outPath) {
    f := FileOpen(cfgPath, "r")
    if !f {
        throw ValueError("无法打开 " . cfgPath)
    }
    cfgLen := f.Length
    cfgBuf := Buffer(cfgLen)
    try {
        f.RawRead(cfgBuf, cfgLen)
        f.Close()
    } catch as e {
        throw ValueError("config.dat 数据不合法，读取失败qwq")
    }

    keyBytes := StringToBytes(keyStr, "UTF-8")
    if (keyBytes.Length != 16) {
        throw ValueError("密钥必须 16 字节，当前 " . keyBytes.Length)
    }
    keyBuf := Buffer(16)
    loop 16 {
        NumPut("UChar", keyBytes[A_Index], keyBuf, A_Index - 1)
    }

    maxOut := cfgLen - 32
    outBuf := Buffer(maxOut)

    ret := DllCall(DLL_PATH "\config_decrypt"
        , "Ptr", cfgBuf.Ptr, "Int", cfgLen
        , "Ptr", keyBuf.Ptr
        , "Ptr", outBuf.Ptr, "Int", maxOut
        , "Int")

    if (ret < 0) {
        msg := ""
        switch ret {
            case -1: msg := "文件太小"
            case -2: msg := "magic 不对（文件被破坏或不是 hctf 格式）"
            case -3: msg := "密文长度非法"
            case -4: msg := "输出缓冲区不足"
            case -5: msg := "PKCS7 填充非法（密钥错误？）"
            default: msg := "未知错误 " . ret
        }
        throw ValueError("config_decrypt 失败: " . msg)
    }

    fo := FileOpen(outPath, "w")
    fo.RawWrite(outBuf, ret)
    fo.Close()

    return ret
}

XXTEA_EncryptInPlace(v, k) {
    n := v.Length
    if (n < 2) {
        throw ValueError("XXTEA 要求至少 2 个 uint32")
    }

    q := 6 + 52 // n
    sum := 0
    z := v[n]

    loop q {
        sum := (sum + XXTEA_DELTA) & 0xFFFFFFFF
        e := (sum >> 2) & 3

        loop n - 1 {
            i := A_Index - 1
            y := v[i + 2]                 ; v[i+1]，AHK 索引从 1 开始
            mx := (((z >> 5) ^ (y << 2)) + ((y >> 3) ^ (z << 4))) ^ ((sum ^ y) + (k[((i & 3) ^ e) + 1] ^ z))
            v[i + 1] := (v[i + 1] + mx) & 0xFFFFFFFF
            z := v[i + 1]
        }

        ; 处理最后一个元素（i = n-1），y 回绕到 v[0]
        y := v[1]
        mx := (((z >> 5) ^ (y << 2)) + ((y >> 3) ^ (z << 4))) ^ ((sum ^ y) + (k[(((n - 1) & 3) ^ e) + 1] ^ z))
        v[n] := (v[n] + mx) & 0xFFFFFFFF
        z := v[n]
    }
}

XXTEA_PKCS7Pad4Min8(data) {
    padLen := 4 - Mod(data.Length, 4)
    if (padLen = 0) {
        padLen := 4
    }
    if (data.Length + padLen < 8) {
        padLen += 4
    }

    out := data.Clone()
    loop padLen {
        out.Push(padLen)
    }
    return out
}

XXTEA_BytesToUInt32(bytes, offset) {
    ; offset 为 0-based 字节偏移
    b1 := bytes[offset + 1], b2 := bytes[offset + 2]
    b3 := bytes[offset + 3], b4 := bytes[offset + 4]
    return (b1 | (b2 << 8) | (b3 << 16) | (b4 << 24)) & 0xFFFFFFFF
}

XXTEA_AppendUInt32(bytes, val) {
    bytes.Push(val & 0xFF)
    bytes.Push((val >> 8) & 0xFF)
    bytes.Push((val >> 16) & 0xFF)
    bytes.Push((val >> 24) & 0xFF)
}

XXTEA_KeyToUInt32Array(keyBytes) {
    if (keyBytes.Length != 16) {
        throw ValueError("XXTEA 密钥必须为 16 字节")
    }
    k := []
    loop 4 {
        offset := (A_Index - 1) * 4
        k.Push(XXTEA_BytesToUInt32(keyBytes, offset))
    }
    return k
}

PKCS7_Pad(data, blockSize := 8) {
    padLen := blockSize - (Mod(data.Length, blockSize))
    if (padLen = 0) {
        padLen := blockSize
    }
    loop padLen {
        data.Push(padLen)
    }
    return data
}

StringToBytes(str, encoding := "UTF-8") {
    size := StrPut(str, encoding)
    buf := Buffer(size)
    StrPut(str, buf, encoding)
    bytes := []
    loop size - 1 {
        bytes.Push(NumGet(buf, A_Index - 1, "UChar"))
    }
    return bytes
}

BytesToInt32(bytes, offset) {
    b1 := bytes[offset + 1], b2 := bytes[offset + 2]
    b3 := bytes[offset + 3], b4 := bytes[offset + 4]
    return (b1 | (b2 << 8) | (b3 << 16) | (b4 << 24)) & 0xFFFFFFFF
}

Int32ToBytes(val, bytes, offset) {
    bytes[offset + 1] := val & 0xFF
    bytes[offset + 2] := (val >> 8) & 0xFF
    bytes[offset + 3] := (val >> 16) & 0xFF
    bytes[offset + 4] := (val >> 24) & 0xFF
}

Base64Enc(bytes) {
    if (bytes.Length = 0) {
        return ""
    }
    static chars := "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/"
    res := "", i := 1
    while i <= bytes.Length {
        b1 := bytes[i]
        b2 := (i + 1 <= bytes.Length) ? bytes[i + 1] : 0
        b3 := (i + 2 <= bytes.Length) ? bytes[i + 2] : 0
        res .= SubStr(chars, (b1 >> 2) + 1, 1)
        res .= SubStr(chars, ((b1 & 3) << 4 | (b2 >> 4)) + 1, 1)
        res .= (i + 1 <= bytes.Length) ? SubStr(chars, ((b2 & 15) << 2 | (b3 >> 6)) + 1, 1) : "="
        res .= (i + 2 <= bytes.Length) ? SubStr(chars, (b3 & 63) + 1, 1) : "="
        i += 3
    }
    return res
}
