package pretty

import (
	"strconv"
	"strings"
)

// plainTable lays out unwrapped, printable ASCII columns of strings or
// integers. Leave wrapping, Unicode cell widths and mixed types to go-pretty.
func plainTable(rows []map[string]any, columns []string) (string, bool) {
	n := len(columns)
	if n == 0 || len(rows)+1 > (1<<18)/n {
		return "", false
	}
	cells := make([]string, (len(rows)+1)*n)
	widths := make([]int, n)
	right := make([]bool, n)
	for j, key := range columns {
		heading := header(key)
		if heading == "" || !plainCell(heading) {
			return "", false
		}
		widths[j], cells[j] = len(heading), heading
		for i, row := range rows {
			var s string
			numeric := true
			switch x := row[key].(type) {
			case string:
				if !plainCell(x) {
					return "", false
				}
				s, numeric = x, false
			case int:
				s = strconv.Itoa(x)
			case int64:
				s = strconv.FormatInt(x, 10)
			case uint64:
				s = strconv.FormatUint(x, 10)
			default:
				return "", false
			}
			if i > 0 && numeric != right[j] {
				return "", false
			}
			right[j] = numeric
			cells[(i+1)*n+j] = s
			widths[j] = max(widths[j], len(s))
		}
	}

	var out strings.Builder
	line := func(left, join, end string) string {
		var b strings.Builder
		b.WriteString(left)
		for j, width := range widths {
			if j > 0 {
				b.WriteString(join)
			}
			b.WriteString(strings.Repeat("─", width+2))
		}
		b.WriteString(end)
		b.WriteByte('\n')
		return b.String()
	}
	separator := line("├", "┼", "┤")
	out.Grow(len(separator) * (len(rows) + 2))
	out.WriteString(line("╭", "┬", "╮"))
	for i := 0; i < len(cells); i += n {
		if i > 0 {
			out.WriteString(separator)
		}
		out.WriteString("│")
		for j, width := range widths {
			value := cells[i+j]
			padding := strings.Repeat(" ", width-len(value)+1)
			if right[j] {
				out.WriteString(padding)
				out.WriteString(value)
				out.WriteByte(' ')
			} else {
				out.WriteByte(' ')
				out.WriteString(value)
				out.WriteString(padding)
			}
			out.WriteString("│")
		}
		out.WriteByte('\n')
	}
	out.WriteString(line("╰", "┴", "╯"))
	return out.String(), true
}
