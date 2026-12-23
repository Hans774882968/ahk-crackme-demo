# 【网安浪着玩】AHK Crackme Demo

## 运行效果

注册失败的效果：

![1-注册失败.png](./README_assets/1-注册失败.png)

注册成功的效果：

![2-注册成功.png](./README_assets/2-注册成功.png)

## 引言

最初的提示词：

```
大佬请写一个AHK脚本，输入用户名和序列号，算法是用户名加盐，然后Tea加密，最后AES。模拟一个小型的付费软件
```

发现qwen给了两个按钮，并且AES是通过调用PowerShell实现的，不符合预期，于是：

```
大佬：

1. 需要输入用户名和序列号两个字段，但只需要一个按钮，按钮做的事是加密用户名，然后验证它和用户输入的序列号是否一致
2. AES部分希望调用dll实现，dll先用Python写相关代码再编译成dll。请给出相应的操作步骤
3. 请额外给一段Python代码，按同样的流程实现keygen
```

可能qwen老师降智了，写出的TEA加密代码有问题（后面再介绍怎么解决的），但是它给的AES调用方案我认为还不错，这里简单介绍下：

1. 找到一个用c语言实现AES加密算法的开源项目 https://github.com/kokke/tiny-AES-C 复制它的`aes.h, aes.c`进项目
2. cython进行简单调用（`utils.pyx`），并编写`setup.py`把cython代码编译为dll。编译命令：`python setup.py build_ext --inplace`。编译产物有：`utils.h, utils_api.h, utils.c`，build文件夹和我们想要的pyd文件`utils.cp310-win_amd64.pyd`，把`.pyd`重命名为`.dll`即可
3. 在AHK中调用这个dll

`setup.py`初版代码：

```python
from setuptools import setup, Extension
from Cython.Build import cythonize
import sys

ext_modules = [
    Extension(
        name="utils",
        sources=["utils.pyx", "aes.c"],
        include_dirs=["."],  # 确保编译器能找到同目录下的 aes.h
    )
]

setup(
    name="utils_dll",
    ext_modules=cythonize(ext_modules, compiler_directives={"language_level": "3"}),
)
```

但是编译dll的过程并不顺利，这里简单介绍下我这些年踩过的那些坑

### 编译dll踩坑记录

我本地是Python3.10，有VS2019，但是没有`cl.exe`。默认情况下setuptools会调用`cl.exe`，所以代码会报错。我本地有mingw64，所以我打算让setuptools调用mingw64的`gcc`来完成编译。请教qwen大佬得到：去`<python安装路径>\Lib\distutils`下新建`distutils.cfg`：

```ini
[build]
compiler=mingw32
```

即可。但我再次编译后得到一个新的错误：

```
  File "<python安装路径>\lib\distutils\cygwinccompiler.py", line 84, in get_msvcr
    raise ValueError("Unknown MS Compiler version %s " % msc_ver)
ValueError: Unknown MS Compiler version 1929
```

这个1929是啥？再次请教qwen大佬才了解到：`distutils`即使在使用 MinGW，也会检查当前的 Python 是用哪个版本的 MSVC 编译的。我的 Python 3.10 是用 MSVC 版本 1929 (VS2019) 编译的，但 Python 3.10 的`cygwinccompiler.py`源码里的版本列表没有更新到 1929，它不认识这个版本号，就报错了。qwen大佬给出的做法就是魔改`cygwinccompiler.py`：

```python
elif msc_ver in ('1900', '1910', '1914', '1920', '1929'):
    return ['vcruntime140']
else:
    raise ValueError("Unknown MS Compiler version %s " % msc_ver)
```

看输出，调用的终于是`gcc`命令了。但亲测这样会给`gcc`命令传入一个不期望的参数`-lvcruntime140`，导致神秘报错。我大胆盲猜这样改代码就不会传那个参数：

```python
elif msc_ver == '1929':
    return []
```

结果怎么着？还真给我猜对了，终于成功编译出了pyd文件。但当我直接用AHK脚本调用DLL时，发现DLL能成功加载，但不能成功调用`aes_cbc_encrypt`：

```cpp
retLen := DllCall(DLL_PATH "\aes_cbc_encrypt",
    "Ptr", pData, "Int", dataLen,
    "Ptr", pKey, "Ptr", pIV,
    "Ptr", pOut, "Int")
```

打开IDA才发现，没有`aes_cbc_encrypt`这个函数名。这又是怎么回事呢？多年的逆向经验告诉我，我们想要的`aes_cbc_encrypt`的代码肯定都在里边，只不过函数名被去掉了。跟qwen论辩了半天都没有可用的解决方案，于是我转向迪普希克大佬。我逐一尝试迪普希克大佬给出的方案，终于它的《✅ 方案二：使用 .def 文件明确指定导出名称》可以解决问题！具体操作：

首先定义`utils.def`：

```def
LIBRARY utils
EXPORTS
    aes_cbc_encrypt
```

然后`setup.py`新增：`extra_link_args=["utils.def"],`。终于，`aes_cbc_encrypt`函数能够被AHK脚本调用了！

### 拿到正确的TEA加密代码

dll的问题解决了，但前面qwen大佬给的TEA加密代码也有问题，并且让它自己修改也失败了。我对它心灰意冷了，便转向迪普希克大佬。很快，迪普希克大佬就给出了和Python版本的TEA加密对齐的代码，但它告诉我：

> 你这份 Python 实现的 TEA 不是标准 TEA（标准 TEA 是 `v0 += ((v1<<4)+k0) ^ (v1+sum) ^ ((v1>>5)+k1)`，key 索引固定为 `0/1/2/3` 轮换）。你这里的 `k[sum & 3] / k[(sum>>11) & 3]` 更像某种私有变体

我去！这么坑？我便赶紧问它：“谢谢大佬！我想确认一下，Python版本的实现和标准tea相比具体有哪些差异？更安全吗”，得到否定的回答后，我只好改变思路，让它用AHK脚本实现一份标准的XXTEA加密代码：“谢谢大佬！那请你帮我实现Python和AHK版本的xxtea。有现成的包优先用现成的，没有再手打”

TODO

XXTEA加密结果验证： https://www.codertools.net/tools/tea.php?lang=zh
