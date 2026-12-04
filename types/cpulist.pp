# @summary A CPU list entry: a non-negative CPU number, or a range such as '6-11'.
#   Ordering within a range (for example '5-3') is not checked.
type Irqbalance::CpuList = Array[Variant[Integer[0], Pattern[/\A\d+(-\d+)?\z/]]]
