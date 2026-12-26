// Corelibs Foundation may expose a proxy CONNECT as the origin response.
// The Linux test transport suppresses CONNECT headers and honors SSL_CERT_FILE.
#ifdef __linux__
#include "GrabbitSystem.h"
#include <curl/curl.h>
#include <string.h>
#include <stdlib.h>
struct context { void *ctx; gb_chunk call; };
static size_t body(char *p,size_t s,size_t n,void *arg){
    struct context *c=arg;
    return c->call(c->ctx,0,(unsigned char *)p,s*n)?s*n:0;
}
static size_t header(char *p,size_t s,size_t n,void *arg){
    struct context *c=arg;
    return c->call(c->ctx,1,(unsigned char *)p,s*n)?s*n:0;
}
static int progress(void *arg,curl_off_t a,curl_off_t b,curl_off_t d,curl_off_t e){
    struct context *c=arg;
    return !c->call(c->ctx,2,NULL,0);
}
int gb_https(const char *url,const char *headers,const char *ca,void *ctx,gb_chunk callback){
    struct context c={ctx,callback};
    CURL *h=curl_easy_init();
    if(!h) return CURLE_FAILED_INIT;
    struct curl_slist *list=NULL;
    char *copy=strdup(headers),*save=NULL;
    if(!copy){curl_easy_cleanup(h);return CURLE_OUT_OF_MEMORY;}
    for(char *p=strtok_r(copy,"\n",&save);p;p=strtok_r(NULL,"\n",&save)){
        struct curl_slist *next=curl_slist_append(list,p);
        if(!next){free(copy);curl_slist_free_all(list);curl_easy_cleanup(h);return CURLE_OUT_OF_MEMORY;}
        list=next;
    }
    free(copy);
    curl_easy_setopt(h,CURLOPT_URL,url);
    curl_easy_setopt(h,CURLOPT_HTTPHEADER,list);
    curl_easy_setopt(h,CURLOPT_SUPPRESS_CONNECT_HEADERS,1L);
    curl_easy_setopt(h,CURLOPT_FOLLOWLOCATION,0L);
    curl_easy_setopt(h,CURLOPT_NOSIGNAL,1L);
    curl_easy_setopt(h,CURLOPT_CONNECTTIMEOUT,30L);
    curl_easy_setopt(h,CURLOPT_LOW_SPEED_LIMIT,1L);
    curl_easy_setopt(h,CURLOPT_LOW_SPEED_TIME,60L);
    curl_easy_setopt(h,CURLOPT_WRITEFUNCTION,body);
    curl_easy_setopt(h,CURLOPT_WRITEDATA,&c);
    curl_easy_setopt(h,CURLOPT_HEADERFUNCTION,header);
    curl_easy_setopt(h,CURLOPT_HEADERDATA,&c);
    curl_easy_setopt(h,CURLOPT_NOPROGRESS,0L);
    curl_easy_setopt(h,CURLOPT_XFERINFOFUNCTION,progress);
    curl_easy_setopt(h,CURLOPT_XFERINFODATA,&c);
    if(ca && *ca) curl_easy_setopt(h,CURLOPT_CAINFO,ca);
    CURLcode result=curl_easy_perform(h);
    curl_easy_cleanup(h);
    curl_slist_free_all(list);
    return result;
}
#endif
