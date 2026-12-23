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
        aesEncBytes := AES_Encrypt_By_DLL(dataBytesRes1, AES_KEY_STR, AES_IV_STR)
        computedSerial := Base64Enc(aesEncBytes)

        ; 这里 = 不区分大小写，而我在这里期望区分大小写
        if (computedSerial == serial) {
            MsgBox("验证成功！欢迎使用本软件。", "AHK Crackme - 成功", "Iconi")
        } else {
            MsgBox("序列号无效！", "AHK Crackme - 失败", "Icon!")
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
