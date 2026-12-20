// Prints what the part does with random formulas.
#include <black/logic/parser.hpp>
#include <black/logic/prettyprint.hpp>
#include <cstdlib>
#include <iostream>
#include <random>

static std::mt19937 rng;
static int pick(int n) { return static_cast<int>(rng() % n); }

static std::string make(int depth) {
    static const char *atoms[] = {"p", "q", "r1", "True", "False", "{a b}"};
    static const char *unary[] = {"!", "X", "wX", "F", "G", "Y", "Z", "O", "H"};
    static const char *binary[] = {"&&", "||", "->", "<->", "U", "R", "W", "M", "S", "T"};
    static const char *fol[] = {"x = y", "x + 1 < y * 2", "f(x) >= 3", "P(x, y)", "x - y - 1 != -2",
                                "exists x . P(x)", "forall y . x < y"};
    if (depth == 0) return pick(6) ? atoms[pick(6)] : fol[pick(7)];
    switch (pick(4)) {
        case 0: return std::string(unary[pick(9)]) + " " + make(depth - 1);
        case 1: return "(" + make(depth - 1) + ")";
        default: return make(depth - 1) + " " + binary[pick(10)] + " " + make(depth - 1);
    }
}

int main(int, char **argv) {
    rng.seed(atoi(argv[1]));
    for (int k = 0; k < atoi(argv[2]); k++) {
        std::string text = make(pick(4));
        // Leaves the braces alone, because the clean lexer never returns on an open one.
        int at = pick(static_cast<int>(text.size()));
        if (pick(8) == 0 && text[at] != '{' && text[at] != '}') text.erase(at, 1);
        try {
            black::alphabet sigma;
            auto f = black::parse_formula(sigma, text);
            std::cout << (f ? black::to_string(*f) : "refused") << "\n";
        } catch (const std::exception &e) {
            std::cout << "exception " << e.what() << "\n";
        }
    }
}
