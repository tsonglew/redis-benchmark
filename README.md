# Redis压测方案

一个完整的Redis性能测试方案，支持单点模式、哨兵模式、集群模式的全方位压测。

## 🚀 快速开始

### 环境要求

- Docker & Docker Compose
- Redis CLI
- Python 3.6+
- Linux/macOS 操作系统

### 安装依赖

```bash
# 安装Python依赖
pip3 install redis psutil pandas matplotlib

# 确保Docker服务运行
sudo systemctl start docker
```

### 启动Redis环境

```bash
cd scripts

# 启动单点模式
./start_redis.sh standalone

# 启动哨兵模式  
./start_redis.sh sentinel

# 启动集群模式
./start_redis.sh cluster

# 查看所有模式状态
./start_redis.sh status
```

### 运行压测

```bash
# 基础性能测试
./benchmark.sh -m standalone -t basic

# 吞吐量测试
./benchmark.sh -m cluster -t throughput -c 200 -n 1000000

# 完整测试套件
./run_full_benchmark.sh
```

## 📁 项目结构

```
redis-benchmark/
├── docker/                    # Docker配置文件
│   ├── standalone/            # 单点模式
│   │   ├── docker-compose.yml
│   │   ├── redis.conf
│   │   ├── prometheus.yml
│   │   └── grafana/
│   ├── sentinel/              # 哨兵模式
│   │   ├── docker-compose.yml
│   │   ├── redis-master.conf
│   │   ├── redis-slave.conf
│   │   ├── sentinel.conf
│   │   └── grafana/
│   └── cluster/               # 集群模式
│       ├── docker-compose.yml
│       ├── redis-cluster.conf
│       └── grafana/
├── scripts/                   # 压测脚本
│   ├── benchmark.sh           # 主压测脚本
│   ├── start_redis.sh         # Redis启动脚本
│   ├── run_full_benchmark.sh  # 完整测试套件
│   ├── performance_monitor.py # 性能监控脚本
│   ├── cleanup.lua            # 数据清理脚本
│   └── merge_results.py       # 结果合并脚本
├── docs/                      # 文档
│   ├── test_plan.md           # 详细测试方案
│   └── optimization_guide.md  # 调优指南
├── results/                   # 测试结果
└── README.md                  # 本文件
```

## 🧪 测试模式

### 单点模式 (Standalone)
- **用途**: 开发测试、小规模应用
- **端口**: Redis(6379), Prometheus(9090), Grafana(3000)
- **特点**: 简单部署，性能最优

### 哨兵模式 (Sentinel) 
- **用途**: 生产环境高可用
- **端口**: Master(6379), Slaves(6380,6381), Sentinels(26379-26381)
- **特点**: 自动故障转移，读写分离

### 集群模式 (Cluster)
- **用途**: 大规模高性能场景
- **端口**: 节点(7001-7006), 集群总线(17001-17006)  
- **特点**: 水平扩展，数据分片

## 📊 测试类型

### 基础性能测试 (Basic)
```bash
./benchmark.sh -m standalone -t basic -c 50 -n 100000
```
测试各种数据结构的基本操作性能。

### 吞吐量测试 (Throughput)
```bash
./benchmark.sh -m cluster -t throughput -c 100 -n 500000
```
测试不同并发连接数下的QPS表现。

### 延迟测试 (Latency) 
```bash
./benchmark.sh -m sentinel -t latency -c 50 -n 100000
```
测试P50/P90/P99延迟分布。

### 并发测试 (Concurrent)
```bash  
./benchmark.sh -m cluster -t concurrent -c 200 --threads 4
```
多线程并发压测。

### 大数据测试 (Large Data)
```bash
./benchmark.sh -m standalone -t large_data -c 50 -n 50000
```
测试不同数据大小的性能影响。

## 📈 监控和可视化

每个模式都配置了完整的监控栈：

- **Prometheus**: 指标收集 (http://localhost:9090)
- **Grafana**: 可视化仪表板 (http://localhost:3000, admin/admin)
- **Redis Exporter**: Redis指标导出

### 性能监控脚本
```bash
# 实时性能监控
python3 performance_monitor.py -m cluster -o metrics.csv -i 5

# 生成性能报告
python3 performance_monitor.py --help
```

## 📋 测试报告

### 核心性能指标

| 指标 | 说明 | 监控阈值 |
|------|------|----------|
| QPS/TPS | 每秒查询/事务数 | >50,000 |
| P50延迟 | 50%请求延迟 | <2ms |
| P99延迟 | 99%请求延迟 | <10ms |
| CPU使用率 | 系统CPU占用 | <80% |
| 内存使用率 | 系统内存占用 | <80% |
| 连接数 | 并发连接数量 | <10,000 |

### 预期性能基准

| 模式 | SET(ops/sec) | GET(ops/sec) | P50延迟(ms) | 内存占用(MB) |
|------|--------------|--------------|-------------|--------------|
| 单点 | 80,000+ | 100,000+ | <1 | 50 |
| 哨兵 | 70,000+ | 90,000+ | <1.5 | 150 |
| 集群 | 120,000+ | 150,000+ | <2 | 300 |

## 🔧 调优指南

详细的性能调优指南请参考：[docs/optimization_guide.md](docs/optimization_guide.md)

### 关键优化点
- **内存配置**: maxmemory, maxmemory-policy
- **持久化策略**: RDB vs AOF配置
- **网络优化**: io-threads, tcp-keepalive
- **数据结构**: 合理选择数据类型和编码

## 🛠️ 故障排查

### 常见问题

1. **Redis连接失败**
   ```bash
   # 检查容器状态
   docker ps
   
   # 查看日志
   ./start_redis.sh logs standalone
   ```

2. **性能测试异常**
   ```bash
   # 检查Redis连接
   redis-cli ping
   
   # 查看慢查询
   redis-cli SLOWLOG GET 10
   ```

3. **监控数据缺失**
   ```bash
   # 检查Prometheus target
   curl http://localhost:9090/api/v1/targets
   
   # 检查Redis Exporter
   curl http://localhost:9121/metrics
   ```

## 📖 详细文档

- [详细测试方案](docs/test_plan.md) - 完整的测试设计和实施方案
- [性能调优指南](docs/optimization_guide.md) - Redis性能优化最佳实践

## 🤝 使用示例

### 快速性能验证
```bash
# 1. 启动Redis集群
./scripts/start_redis.sh cluster

# 2. 等待集群就绪
sleep 30

# 3. 运行基础性能测试
./scripts/benchmark.sh -m cluster -t basic -c 100 -n 100000

# 4. 查看结果
ls -la results/
```

### 完整性能评估
```bash
# 运行所有模式的完整测试
./scripts/run_full_benchmark.sh

# 测试完成后查看综合报告
cat results/full_benchmark_*/comprehensive_report.md
```

### 自定义测试
```bash
# 高并发吞吐量测试
./scripts/benchmark.sh -m cluster -t throughput -c 500 -n 2000000

# 大数据延迟测试  
./scripts/benchmark.sh -m standalone -t latency -c 50 -d 4096

# 多线程并发测试
./scripts/benchmark.sh -m sentinel -t concurrent -c 200 --threads 8
```

## 📞 技术支持

如果您在使用过程中遇到问题：

1. 查看[故障排查](#-故障排查)部分
2. 检查[详细文档](docs/)
3. 提交Issue描述问题详情

## 📄 许可证

本项目采用MIT许可证，详情请查看[LICENSE](LICENSE)文件。

---

**注意**: 请根据实际环境调整配置参数，生产环境使用前务必进行充分测试。