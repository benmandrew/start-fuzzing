// Prints what the part does with random graphs and link histories.
#include "algorithm/graph.h"
#include "algorithm/graph_pi.h"
#include "algorithm/heap.h"
#include "algorithm/link_hist.h"
#include "algorithm/node.h"
#include "algorithm/pathfind.h"

static int pick(int n) { return rand() % n; }

static void make(Node *g) {
  memset(g, 0, MAX_NODE_NUM * sizeof(Node));
  graph_init(g);
  for (int i = 0; i < MAX_NODE_NUM; i++) {
    if (pick(3) == 0) continue;
    node_init(&g[i], pick(MAX_NODE_FAN + 1));
    g[i].timestamp = pick(5);
    int base = pick(MAX_NODE_NUM);
    for (int j = 0; j < g[i].n_neighbours; j++) {
      int id = (base + j * 5) % MAX_NODE_NUM + 1;
      if (id == i + 1) id = id % MAX_NODE_NUM + 1;
      g[i].neighbour_ids[j] = id;
      g[i].source_ips[j] = 100 * i + j;
      g[i].neighbour_ips[j] = 1000 * i + j;
      g[i].link_statuses[j] = pick(4) ? LINK_UP : LINK_DOWN;
      g[i].link_metrics[j] = 1 + pick(40) / 2.0;
    }
  }
  for (int i = 0; i < MAX_NODE_NUM; i++)
    for (int j = 0; g[i].state == NODE_SEEN && j < g[i].n_neighbours; j++)
      if (g[g[i].neighbour_ids[j] - 1].state == NODE_UNSEEN)
        g[g[i].neighbour_ids[j] - 1].state = NODE_OPAQUE;
}

static void show(Node *g) {
  for (int i = 0; i < MAX_NODE_NUM; i++)
    printf(" %d:%d:%d:%llu", g[i].id, g[i].state, g[i].n_neighbours, g[i].timestamp);
}

int main(int argc, char **argv) {
  srand(atoi(argv[1]));
  for (int k = 0; k < atoi(argv[2]); k++) {
    Node a[MAX_NODE_NUM], b[MAX_NODE_NUM];
    make(a), make(b);
    if (pick(3) == 0) memcpy(b, a, sizeof a), b[pick(MAX_NODE_NUM)].timestamp++;
    int src = 1 + pick(MAX_NODE_NUM);
    if (a[src - 1].state == NODE_SEEN) {
      struct hop_dest hops[MAX_NODE_NUM];
      pathfind(a, src, hops);
      for (int i = 0; i < MAX_NODE_NUM; i++)
        printf(" %d,%u,%d,%d", hops[i].next_hop, hops[i].dest_ip, hops[i].metric,
               hops[i].next_hop_state);
    }
    printf(" eq%d", nodes_eq(&a[0], &b[0]));
    Node c[MAX_NODE_NUM];
    memcpy(c, a, sizeof a);
    printf(" |%d", merge_in_graph(a, b)), show(a);
    printf(" |%d", merge_in_node(c, &b[pick(MAX_NODE_NUM)])), show(c);
    DijkstraNode d[MAX_NODE_NUM];
    MinHeap h = minheap_alloc(MAX_NODE_NUM);
    int n = 1 + pick(MAX_NODE_NUM);
    for (int i = 0; i < n; i++) {
      d[i].id = i + 1, d[i].tent_dist = 10 + pick(50);
      minheap_insert(&h, &d[i]);
    }
    if (pick(2)) minheap_decrease_dist(&h, 1 + pick(MAX_NODE_NUM), pick(10));
    if (pick(2)) d[pick(n)].tent_dist = pick(60), minheap_build_heap(&h);
    while (h.size > 0) printf(" %.0f", minheap_pop(&h)->tent_dist);
    minheap_dealloc(&h);
    LSTimeSeries ts;
    memset(&ts, 0, sizeof ts);
    unsigned long long now = 1000 + pick(100);
    ts_init(&ts, pick(2) ? LINK_UP : LINK_DOWN, now);
    for (int i = pick(3) ? pick(12) : 50 + pick(40); i > 0; i--)
      ts_toggle_state(&ts, now += 1 + pick(200));
    printf(" ts %d %zu %.6g\n", ts.curr_link_state, ts.n_states,
           ts_compute_metric(&ts, now + 1 + pick(100)));
  }
}
