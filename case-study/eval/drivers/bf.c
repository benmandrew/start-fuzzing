// Prints what the part does with random programs, one line for each.
#include <fcntl.h>
#include <stdio.h>
#include <string.h>

#include "interp.h"
#include "ir.h"
#include "read.h"

static unsigned state;
static int pick(int n) {
        state ^= state << 13, state ^= state >> 17, state ^= state << 5;
        return (int)(state % (unsigned)n);
}

static void make(char *out, int depth) {
        static const char *bits[] = {"+", "-", ">", "<", ".", ",", "+++", ">>", "[-]", "[->+<]", "[->++>-<<]", " x"};
        for (int i = 1 + pick(5); i > 0; i--) {
                if (depth > 0 && pick(4) == 0) {
                        strcat(out, "[");
                        make(out, depth - 1);
                        strcat(out, "]");
                } else {
                        strcat(out, bits[pick(12)]);
                }
        }
}

static void run(struct program p, int in, int out) {
        static struct context_t ctx;
        ctx = init_context(p);
        int end = 0;
        for (int steps = 0; steps < 3000 && !end; steps++) end = interp(&ctx, out, in, false);
        printf(" | %d %zu", end, end ? ctx.dp : 0);
        for (int i = 0; end && i < 12; i++) printf(" %d", ctx.data[i]);
}

int main(int argc, char **argv) {
        (void)argc;
        state = (unsigned)atoi(argv[1]) * 2654435769u | 1;
        int in = open("/dev/zero", O_RDONLY), out = open("/dev/null", O_WRONLY);
        for (int k = atoi(argv[2]); k > 0; k--) {
                char text[4096] = "";
                make(text, 3);
                if (pick(8) == 0) text[pick((int)strlen(text))] = "[]+"[pick(3)];
                clean_whitespace(text);
                struct ReadReturn r = validate(text, strlen(text));
                if (r.type == ERROR) {
                        printf("refused %s\n", r.value.error.message);
                        continue;
                }
                struct program p = string_to_program(r.value.program_str);
                char label[24], *back = program_to_string(&p);
                program_range_to_label(&p, 0, p.length, label, sizeof label);
                printf("%s %zu %d%d %s", back, program_str_length(&p), program_contains_output(&p),
                       program_contains_input(&p), label);
                run(p, in, out);
                optimise_program(&p);
                program_range_to_label(&p, 0, p.length, label, sizeof label);
                printf(" %zu %s", p.length, label);
                run(p, in, out);
                printf("\n");
                free(back), free(p.cmds);
        }
}
