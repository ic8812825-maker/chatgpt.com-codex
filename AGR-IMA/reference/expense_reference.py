"""Independent fold of observed expense batches represented by plain records."""


def balances(observations):
    """Records contain key, action, and booked cents (zero for embedded fills)."""
    recognized, pending, terminated = {}, {}, set()
    for key, action, value in observations:
        if key in terminated:
            raise ValueError("obligation is terminal")
        if action == "quote":
            if key in pending:
                raise ValueError("already quoted")
            pending[key] = value
        elif action == "revise":
            if key not in pending:
                raise ValueError("missing estimate")
            pending[key] = value
        elif action == "pay":
            pending.pop(key, None)
            recognized[key] = value
            terminated.add(key)
        elif action == "release":
            del pending[key]
            terminated.add(key)
        else:
            raise ValueError("unknown observation")
    return recognized, pending, terminated
