// Prints what the part does with random images, one line for each.
#include <cstdio>
#include <cstdlib>

#include "relblock.h"
#include "rle.h"

static void show(const Image& im) {
    printf(" [%d %d", im.w, im.h);
    for (const auto& p : im.data) printf(" %d,%d,%d,%d", p.r, p.g, p.b, p.a);
    printf("]");
}

int main(int, char** argv) {
    std::mt19937 rng(atoi(argv[1]));
    auto pick = [&](int n) { return static_cast<int>(rng() % n); };
    for (int k = 0; k < atoi(argv[2]); k++) {
        int h = 1 + pick(6) * pick(2), w = 1 + pick(8), colours = 1 + pick(3);
        std::vector<ivec4> px(w * h);
        for (auto& p : px) {
            int c = pick(colours);
            p.r = c * 40, p.g = pick(8) ? 7 : 8, p.b = c, p.a = pick(8) ? 255 : 0;
        }
        Image im(px, w, h);
        Rle r(im);
        for (int l : r.lengths) printf("%d ", l);
        show(r.to_image());
        if (h == 1 && pick(2)) r.add_noise_rows(1 + pick(3));
        else r.add_noise(1 + pick(3));
        show(r.to_image());
        RelBlock b(im, 1 + pick(std::min(w, h)));
        show(b.to_image());
        show(b.rel_to_image());
        printf("\n");
    }
}
