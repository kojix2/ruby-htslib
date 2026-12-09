#ifndef RUBY_HTSLIB_NATIVE_H
#define RUBY_HTSLIB_NATIVE_H

#include "ruby.h"
#include <htslib/hts.h>

typedef struct {
    char *path;
    int active;
} ruby_hts_write_index_t;

void htslib_prepare_write_index(ruby_hts_write_index_t *index, VALUE path);
VALUE htslib_close_indexed_file(htsFile **file, ruby_hts_write_index_t *index,
                               int (*save_index)(htsFile *));

void Init_htslib_native_faidx(VALUE native);
void Init_htslib_native_tabix(VALUE native);
void Init_htslib_native_bam(VALUE native);
void Init_htslib_native_bcf(VALUE native);

#endif
