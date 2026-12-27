/* Linux 用の部品が古い glibc（2.17 ほど）でも読めるように、数学の関数を古い版の記号に結ぶ。
   新しい glibc で組むと fmod・pow・exp・log などが GLIBC_2.29・2.38 の記号に結ばれ、古い Linux で読めなくなる。
   build_luaapi.sh が Linux 用を組む時だけ -include で全部のファイルの先頭に入れる。 */
#if defined(__linux__) && defined(__x86_64__)
__asm__(".symver exp,exp@GLIBC_2.2.5");
__asm__(".symver log,log@GLIBC_2.2.5");
__asm__(".symver log2,log2@GLIBC_2.2.5");
__asm__(".symver pow,pow@GLIBC_2.2.5");
__asm__(".symver powf,powf@GLIBC_2.2.5");
__asm__(".symver fmod,fmod@GLIBC_2.2.5");
__asm__(".symver fmodf,fmodf@GLIBC_2.2.5");
__asm__(".symver expf,expf@GLIBC_2.2.5");
__asm__(".symver logf,logf@GLIBC_2.2.5");
__asm__(".symver log2f,log2f@GLIBC_2.2.5");
#endif
