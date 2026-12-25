/* SPDX-License-Identifier: GPL-2.0-or-later */
#ifndef THEAD_H
#define THEAD_H

/* C906 machine-mode CSRs. */
#define THEAD_CSR_MXSTATUS 0x7c0
#define THEAD_CSR_MHCR     0x7c1
#define THEAD_CSR_MCOR     0x7c2
#define THEAD_CSR_MHINT    0x7c5

#define THEAD_STRINGIFY_INNER(value) #value
#define THEAD_STRINGIFY(value) THEAD_STRINGIFY_INNER(value)

/* C906 instruction words for assemblers without T-Head mnemonics. */
#define THEAD_ICACHE_IALL ".long 0x0100000b\n"
#define THEAD_SYNC_I      ".long 0x01a0000b\n"

#endif
