/* SPDX-License-Identifier: MIT */
#include <stdio.h>

int m7_std_probe(void);

int main(void) {
  int status = m7_std_probe();
  if (status == 0) {
    puts("PASS ARM32 Rust threads, system random, subprocess and stdout pipe");
  } else {
    fprintf(stderr, "FAIL ARM32 Rust runtime probe (code %d)\n", status);
  }
  return status;
}
