from setuptools import setup, Extension
from Cython.Build import cythonize
import sys

extra_compile_args = []

if sys.platform == "win32":
    # 强制声明为 64 位 Windows，解决 MinGW 编译 Python 扩展时的常见类型错误
    extra_compile_args.append("-DMS_WIN64")

ext_modules = [
    Extension(
        name="utils",
        sources=["utils.pyx", "aes.c"],
        include_dirs=["."],  # 确保编译器能找到同目录下的 aes.h
        extra_compile_args=extra_compile_args,
        extra_link_args=["utils.def"],
    )
]

setup(
    name="utils_dll",
    ext_modules=cythonize(ext_modules, compiler_directives={"language_level": "3"}),
)
