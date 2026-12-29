package data

// Walk visits value and then its map[string]any and []any descendants.
// Map keys are visited in lexical order and slice elements in index order.
func Walk(value any, visit VisitFunc) error {
	var active ancestors

	var walk func(Path, any) error
	walk = func(path Path, value any) error {
		if id, container := identify(value); container {
			if !active.enter(id, len(path)) {
				return ErrRecursive
			}
			if len(path) >= len(active.first) {
				defer delete(active.deep, id)
			}
		}

		if err := visit(path, value); err != nil {
			return err
		}

		switch value := value.(type) {
		case map[string]any:
			var keys [8]string
			for _, key := range appendSortedKeys(keys[:0], value) {
				if err := walk(childPath(path, key), value[key]); err != nil {
					return err
				}
			}
		case []any:
			for index, child := range value {
				if err := walk(childPath(path, index), child); err != nil {
					return err
				}
			}
		}
		return nil
	}

	return walk(nil, value)
}
