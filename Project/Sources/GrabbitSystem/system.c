#define _GNU_SOURCE
#include "GrabbitSystem.h"
#include <errno.h>
#include <stdio.h>
#include <time.h>
#include <unistd.h>
#include <fcntl.h>
#include <string.h>
#ifdef __APPLE__
#include <sys/xattr.h>
#include <CoreFoundation/CoreFoundation.h>
#include <IOKit/pwr_mgt/IOPMLib.h>
#include <CommonCrypto/CommonDigest.h>
int gb_quarantine(int fd) {
    char value[96];
    snprintf(value, sizeof(value), "0081;%lx;Grabbit;", (unsigned long)time(NULL));
    return fsetxattr(fd,"com.apple.quarantine",value,strlen(value),0,0);
}
int gb_publish(const char *a,const char *b){return renamex_np(a,b,RENAME_EXCL);}
uint32_t gb_awake(void){
    IOPMAssertionID key = 0;
    if(IOPMAssertionCreateWithName(kIOPMAssertionTypePreventUserIdleSystemSleep,
        kIOPMAssertionLevelOn,CFSTR("Grabbit transfer"),&key)!=kIOReturnSuccess) return 0;
    return key;
}
void gb_release(uint32_t key){if(key) IOPMAssertionRelease(key);}
int gb_id(const void *p,size_t n,unsigned char *out){return CC_SHA256(p,(CC_LONG)n,out)!=NULL;}
#else
#include <openssl/evp.h>
int gb_quarantine(int fd){return 0;}
int gb_publish(const char *a,const char *b){return renameat2(AT_FDCWD,a,AT_FDCWD,b,RENAME_NOREPLACE);}
uint32_t gb_awake(void){return 0;}
void gb_release(uint32_t key){}
int gb_id(const void *p,size_t n,unsigned char *out){
    return EVP_Digest(p,n,out,NULL,EVP_sha256(),NULL)==1;
}
#endif
// Bounded verification, reading the same descriptor that received the transfer.
int gb_digest(int fd,int md5,unsigned char *out) {
    unsigned char buf[65536];
    ssize_t n;
    off_t off=0;
#ifdef __APPLE__
    CC_SHA256_CTX sha;
    CC_MD5_CTX legacy;
    if(md5) CC_MD5_Init(&legacy); else CC_SHA256_Init(&sha);
#else
    EVP_MD_CTX *ctx=EVP_MD_CTX_new();
    if(!ctx) return 0;
    int ok=EVP_DigestInit_ex(ctx,md5?EVP_md5():EVP_sha256(),NULL);
#endif
    while((n=pread(fd,buf,sizeof(buf),off))>0){
#ifdef __APPLE__
        if(md5) CC_MD5_Update(&legacy,buf,(CC_LONG)n); else CC_SHA256_Update(&sha,buf,(CC_LONG)n);
#else
        if(ok) ok=EVP_DigestUpdate(ctx,buf,n);
#endif
        off+=n;
    }
#ifdef __APPLE__
    if(n<0) return 0;
    return md5?CC_MD5_Final(out,&legacy):CC_SHA256_Final(out,&sha);
#else
    ok=(ok && n==0 && EVP_DigestFinal_ex(ctx,out,NULL));
    EVP_MD_CTX_free(ctx);
    return ok;
#endif
}
