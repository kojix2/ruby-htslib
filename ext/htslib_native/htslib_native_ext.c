#include "htslib_native.h"
#include <stdlib.h>
#include <string.h>

void htslib_prepare_write_index(ruby_hts_write_index_t *index, VALUE path)
{
    /* HTSlib borrows this filename through hts_close, including across Ruby GC. */
    index->path = strdup(StringValueCStr(path));
    if (!index->path) rb_memerror();
}

VALUE htslib_close_indexed_file(htsFile **file, ruby_hts_write_index_t *index,
                               int (*save_index)(htsFile *))
{
    if (!*file) return INT2NUM(0);

    int had_write_index = index->path != NULL;
    int index_result = index->active ? save_index(*file) : 0;
    int result = hts_close(*file);
    *file = NULL;
    free(index->path);
    index->path = NULL;
    index->active = 0;

    if (index_result < 0) return ID2SYM(rb_intern("index_error"));
    if (result < 0) return INT2NUM(result);
    return had_write_index ? ID2SYM(rb_intern("index_handled")) : INT2NUM(0);
}

static VALUE native_htslib_version(VALUE self)
{
    return rb_str_new_cstr(hts_version());
}

static VALUE selected_fields(VALUE self, VALUE line, VALUE columns)
{
    const char *bytes;
    long length, column_count, field_start = 0, column = 0, offset, i;
    VALUE result;

    StringValue(line);
    Check_Type(columns, T_ARRAY);
    bytes = RSTRING_PTR(line);
    length = RSTRING_LEN(line);
    column_count = RARRAY_LEN(columns);
    result = rb_ary_new_capa(column_count);
    for (i = 0; i < column_count; i++) rb_ary_push(result, Qnil);

    for (offset = 0; offset <= length; offset++) {
        if (offset == length || bytes[offset] == '\t') {
            for (i = 0; i < column_count; i++) {
                long requested = NUM2LONG(rb_ary_entry(columns, i));
                if (requested == column) {
                    rb_ary_store(result, i, rb_str_new(bytes + field_start, offset - field_start));
                }
            }
            column++;
            field_start = offset + 1;
        }
    }
    return result;
}

void Init_htslib_native_ext(void)
{
    VALUE hts = rb_define_module("HTS");
    VALUE native = rb_define_module_under(hts, "Native");
    rb_define_module_function(native, "htslib_version", native_htslib_version, 0);
    rb_define_module_function(native, "selected_fields", selected_fields, 2);
    Init_htslib_native_faidx(native);
    Init_htslib_native_tabix(native);
    Init_htslib_native_bam(native);
    Init_htslib_native_bcf(native);
}
