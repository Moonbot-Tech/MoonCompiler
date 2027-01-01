# Trade feed replay

One operation is **one incoming trade**, including trades merged into an
earlier row. Each iteration replays 2,048 generated Binance-style aggregate
trade messages. There are eight active symbols among 512 dictionary entries.
Half the traffic goes to one symbol. The simulated clock advances by 16 ms per
message, starting five seconds before a minute boundary. These synthetic
inputs make the comparison repeatable.

| Case | Work |
| --- | --- |
| `bot-json` | Project the UTF-8 fields into an order and a Unicode key, look up the market, update price ranges, the 25-entry weighted price window and two EMAs, merge adjacent trades into two rings and drain pending trades into volume buckets. |
| `arb-json` | Project into a row and symbol slice, reuse a UTF-8 lookup buffer, acquire the market lock, count raw trades, publish them to the stream ring, update turnover and merge by side, time, price and size. A merge exits through `finally`. |
| `bot-decoded`, `arb-decoded` | Start from prepared values and symbols. Keep lookup, state changes and publication. |
| `arb-fallthrough` | Same reader and same compiled update procedure as `arb-json`. After a merge continue to the normal end of the protected block. Both paths release the lock in the same `finally`. |

The x86-64 cases use the [published Common reader](../showcase/common/README.md)
and MoonORMot. Darwin ARM64 runs the two decoded cases because the scanner
contains x86-64 assembly. Input generation happens before timing.
Market processing is an independent model. The consumer drains every 64
messages on the replay thread. It models the ordered copy and volume update.
The experiment excludes sockets, decompression, contention, the full history
rebuild, strategy decisions, order placement and rendering.

Before timing, the program checks per-market row counts, raw counts across
the minute boundary and turnover rounded per trade. The input yields 1,417
pending rows and 1,241 arbitrage history rows. A forced wrap checks bar
formation even on short runs. On x86-64 the JSON and decoded routes must
produce matching state digests. For an extended wrap check, run with
`PULSE_ITERATIONS=32` and compare the sample digests as well.

Run from the repository root with two SDK directories, from the same source
tree and with the same MoonORMot checkout.

```text
python qualification/performance/tools/pulse_full.py --baseline-toolchain sdk/A --candidate-toolchain sdk/B --programs trade-feed,product-forms --cases "trade-feed/*,product-forms/trade-buy-sell,product-forms/trade-recent-price" --pairs 24 --output results/trades
```
