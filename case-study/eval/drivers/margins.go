package service

import (
	"fmt"
	"math/rand"
	"os"
	"strconv"
	"testing"
)

// Prints what the part does with random Typst text.
func TestZZDriver(t *testing.T) {
	seed, _ := strconv.Atoi(os.Getenv("SEED"))
	n, _ := strconv.Atoi(os.Getenv("N"))
	rng := rand.New(rand.NewSource(int64(seed)))
	pieces := []string{"= ", "- ", "+ ", "/ ", "word", " ", "\n", "#let x = ", "#f(", ")", "[", "]", "{", "}",
		"$", "`", "```", "\"", "//", "/*", "*/", "<a>", "<", "@ref", "\\", "https://a.b", ";", ".", "#if x ", "else ",
		"#for i in y ", "1", "#", ":", "*", "_", "é", "#show: ", ",", "=>"}
	for k := 0; k < n; k++ {
		s := ""
		for i := rng.Intn(16); i >= 0; i-- {
			s += pieces[rng.Intn(len(pieces))]
		}
		func() {
			defer func() {
				if r := recover(); r != nil {
					fmt.Println("OUT panic")
				}
			}()
			fmt.Println("OUT", scanMarkup([]byte(s)))
		}()
	}
}
