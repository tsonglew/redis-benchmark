# Redis压测方案详细设计

## 1. 概述

本文档详细描述了Redis压测方案的设计与实施，涵盖单点模式、哨兵模式、集群模式的全面性能测试。

## 2. 测试架构

### 2.1 测试环境

- **容器化部署**: 使用Docker Compose确保环境一致性
- **监控体系**: Prometheus + Grafana + Redis Exporter
- **测试工具**: redis-benchmark + 自定义脚本
- **操作系统**: Linux (推荐Ubuntu 20.04+)

### 2.2 测试拓扑

```
┌─────────────────┐    ┌─────────────────┐    ┌─────────────────┐
│   单点模式      │    │   哨兵模式      │    │   集群模式      │
│                 │    │                 │    │                 │
│ ┌─────────────┐ │    │ ┌─────────────┐ │    │ ┌─────────────┐ │
│ │   Redis     │ │    │ │  Master     │ │    │ │  Node 1     │ │
│ │   6379      │ │    │ │   6379      │ │    │ │   7001      │ │
│ └─────────────┘ │    │ └─────────────┘ │    │ └─────────────┘ │
│                 │    │ ┌─────────────┐ │    │ ┌─────────────┐ │
│ ┌─────────────┐ │    │ │  Slave 1    │ │    │ │  Node 2     │ │
│ │ Monitoring  │ │    │ │   6380      │ │    │ │   7002      │ │
│ │ Stack       │ │    │ └─────────────┘ │    │ └─────────────┘ │
│ └─────────────┘ │    │ ┌─────────────┐ │    │ ┌─────────────┐ │
└─────────────────┘    │ │  Slave 2    │ │    │ │  Node 3     │ │
                       │ │   6381      │ │    │ │   7003      │ │
                       │ └─────────────┘ │    │ └─────────────┘ │
                       │ ┌─────────────┐ │    │ ┌─────────────┐ │
                       │ │ Sentinel    │ │    │ │  Node 4     │ │
                       │ │ 26379-26381 │ │    │ │   7004      │ │
                       │ └─────────────┘ │    │ └─────────────┘ │
                       │ ┌─────────────┐ │    │ ┌─────────────┐ │
                       │ │ Monitoring  │ │    │ │  Node 5     │ │
                       │ │ Stack       │ │    │ │   7005      │ │
                       │ └─────────────┘ │    │ └─────────────┘ │
                       └─────────────────┘    │ ┌─────────────┐ │
                                              │ │  Node 6     │ │
                                              │ │   7006      │ │
                                              │ └─────────────┘ │
                                              │ ┌─────────────┐ │
                                              │ │ Monitoring  │ │
                                              │ │ Stack       │ │
                                              │ └─────────────┘ │
                                              └─────────────────┘
```

## 3. 核心性能指标测试

### 3.1 吞吐量测试 (QPS/TPS)

#### 3.1.1 测试目标
- 测量不同并发连接数下的操作吞吐量
- 识别性能拐点和最优并发连接数
- 对比不同数据结构的性能表现

#### 3.1.2 测试配置

| 参数 | 配置值 | 说明 |
|------|--------|------|
| 并发连接数 | 10, 50, 100, 200, 500, 1000 | 递增测试 |
| 请求总数 | 500,000 | 确保统计有效性 |
| 数据大小 | 64 bytes | 标准测试数据 |
| 管道大小 | 1, 10, 50 | 测试批处理效果 |
| 测试命令 | SET, GET, LPUSH, LPOP, SADD, SPOP, ZADD, ZPOP, HSET, HGET | 覆盖主要数据结构 |

#### 3.1.3 测试脚本示例
```bash
# 吞吐量测试
./benchmark.sh -m standalone -t throughput -c 100 -n 500000
./benchmark.sh -m sentinel -t throughput -c 100 -n 500000  
./benchmark.sh -m cluster -t throughput -c 100 -n 500000
```

#### 3.1.4 预期结果指标

| 模式 | SET (ops/sec) | GET (ops/sec) | 备注 |
|------|---------------|---------------|------|
| 单点模式 | 80,000+ | 100,000+ | 基准性能 |
| 哨兵模式 | 70,000+ | 90,000+ | 10-15%性能下降 |
| 集群模式 | 120,000+ | 150,000+ | 横向扩展优势 |

### 3.2 延迟测试 (P50/P90/P99)

#### 3.2.1 测试目标
- 测量响应延迟分布
- 识别延迟异常值和系统抖动
- 评估不同负载下的延迟稳定性

#### 3.2.2 测试配置

| 参数 | 配置值 | 说明 |
|------|--------|------|
| 并发连接数 | 50 | 适中并发避免队列堆积 |
| 持续时间 | 60秒 | 获得稳定的延迟分布 |
| 采样间隔 | 1秒 | 延迟历史记录 |
| 测试命令 | SET, GET | 核心操作 |

#### 3.2.3 延迟阈值标准

| 百分位 | 优秀 | 良好 | 可接受 | 需优化 |
|--------|------|------|--------|--------|
| P50 | <1ms | <2ms | <5ms | >5ms |
| P90 | <2ms | <5ms | <10ms | >10ms |
| P99 | <5ms | <10ms | <20ms | >20ms |
| P99.9 | <10ms | <20ms | <50ms | >50ms |

### 3.3 资源消耗监控

#### 3.3.1 CPU使用率
- **监控指标**: 整体CPU使用率、用户态/内核态时间分配
- **告警阈值**: 持续>80%需要关注，>90%需要优化
- **采集频率**: 5秒间隔

#### 3.3.2 内存使用
- **Redis内存**: used_memory, used_memory_rss, used_memory_peak
- **系统内存**: 总内存、可用内存、缓存使用
- **监控阈值**: Redis内存>物理内存的70%需要关注

#### 3.3.3 磁盘IO
- **读写IOPS**: 磁盘读写次数统计
- **读写带宽**: 磁盘读写字节数统计
- **IO等待**: iowait百分比
- **持久化影响**: RDB/AOF对IO的影响

#### 3.3.4 网络带宽
- **入站/出站流量**: 网络接收/发送字节数
- **连接数统计**: 当前连接数、历史最大连接数
- **网络延迟**: 网络包的传输延迟

### 3.4 连接数与并发处理能力

#### 3.4.1 连接数测试

| 测试阶段 | 连接数范围 | 测试目的 |
|----------|------------|----------|
| 基础测试 | 1-100 | 确定基准性能 |
| 压力测试 | 100-1000 | 寻找性能拐点 |
| 极限测试 | 1000-10000 | 确定最大连接数 |

#### 3.4.2 并发处理测试
```bash
# 多线程并发测试
./benchmark.sh -m cluster -t concurrent -c 200 -n 500000 --threads 4
```

## 4. 场景化性能测试

### 4.1 基准性能测试

#### 4.1.1 测试条件
- **环境**: 标准化容器环境，资源限制明确
- **数据**: 64字节标准数据
- **并发**: 50个并发连接
- **持续时间**: 5分钟稳定测试

#### 4.1.2 关键指标
- **单节点吞吐量**: 每秒处理请求数
- **平均延迟**: P50响应时间
- **资源占用**: CPU/内存稳定状态占用率

#### 4.1.3 标准基准值

| 模式 | 吞吐量(ops/sec) | P50延迟(ms) | CPU占用(%) | 内存占用(MB) |
|------|-----------------|-------------|------------|--------------|
| 单点 | 60,000 | 0.8 | 25 | 50 |
| 哨兵 | 50,000 | 1.0 | 30 | 150 |
| 集群 | 90,000 | 1.2 | 40 | 300 |

### 4.2 峰值压力测试

#### 4.2.1 测试条件
- **极限并发**: 1000+并发连接
- **大数据量**: 持续大量请求（100万+）
- **混合负载**: 读写混合场景

#### 4.2.2 关键指标
- **系统稳定性**: 错误率<0.1%
- **降级表现**: 性能下降幅度<50%
- **恢复能力**: 压力结束后恢复时间<30秒

#### 4.2.3 压力测试脚本
```bash
# 极限压力测试
for connections in 100 500 1000 2000; do
    ./benchmark.sh -m cluster -t throughput -c $connections -n 1000000
    sleep 60  # 恢复间隔
done
```

### 4.3 故障恢复测试

#### 4.3.1 节点宕机测试

**哨兵模式故障测试**:
```bash
# 模拟主节点宕机
docker stop redis-master

# 监控故障转移时间
redis-cli -h localhost -p 26379 sentinel get-master-addr-by-name mymaster

# 恢复节点
docker start redis-master
```

**集群模式故障测试**:
```bash
# 模拟节点宕机
docker stop redis-node-1

# 检查集群状态
redis-cli -h localhost -p 7002 cluster nodes

# 恢复节点
docker start redis-node-1
```

#### 4.3.2 网络分区测试
```bash
# 使用iptables模拟网络分区
iptables -A INPUT -s 172.20.0.2 -j DROP
iptables -A OUTPUT -d 172.20.0.2 -j DROP

# 测试分区期间的行为
# ...

# 恢复网络
iptables -D INPUT -s 172.20.0.2 -j DROP
iptables -D OUTPUT -d 172.20.0.2 -j DROP
```

#### 4.3.3 故障恢复指标

| 故障类型 | 检测时间 | 恢复时间 | 数据一致性 |
|----------|----------|----------|------------|
| 主节点宕机 | <30s | <60s | 强一致性 |
| 从节点宕机 | <30s | <30s | 最终一致性 |
| 网络分区 | <30s | <60s | 分区容忍 |

### 4.4 持久化场景测试

#### 4.4.1 不同刷盘策略测试

**RDB策略测试**:
```bash
# 配置不同的save参数
save 900 1      # 15分钟内至少1个key变化
save 300 10     # 5分钟内至少10个key变化  
save 60 10000   # 1分钟内至少10000个key变化
```

**AOF策略测试**:
```bash
appendfsync always    # 每个写命令都同步
appendfsync everysec  # 每秒同步一次
appendfsync no        # 由OS决定同步时机
```

#### 4.4.2 持久化性能影响

| 持久化策略 | 性能影响 | 数据安全性 | 推荐场景 |
|------------|----------|------------|----------|
| RDB only | 很小 | 可能丢失最近数据 | 允许少量数据丢失 |
| AOF everysec | 小 | 最多丢失1秒数据 | 生产环境推荐 |
| AOF always | 大(50%+) | 完全不丢失 | 关键数据场景 |
| 双重备份 | 中等 | 最高安全性 | 金融等关键业务 |

## 5. 性能边界与限制

### 5.1 单节点容量天花板

#### 5.1.1 内存限制
- **理论上限**: 取决于系统内存和maxmemory配置
- **实际建议**: 不超过物理内存的75%
- **大key影响**: 单个key超过10MB影响性能

#### 5.1.2 连接数限制
- **系统限制**: ulimit -n 设置
- **Redis限制**: maxclients 配置（默认10000）
- **网络限制**: TCP连接池耗尽

#### 5.1.3 QPS限制
- **CPU密集型**: 主要受CPU单核性能限制
- **网络IO限制**: 受网络带宽和延迟影响
- **内存带宽**: 大数据量操作受内存带宽限制

### 5.2 集群容量扩展

#### 5.2.1 水平扩展能力
- **节点数量**: 理论上限1000个节点
- **槽位分配**: 16384个槽位的分配策略
- **网络开销**: 节点间通信的O(N²)复杂度

#### 5.2.2 扩展测试脚本
```bash
# 测试不同节点数的性能
for nodes in 3 6 9 12; do
    # 重新配置集群
    setup_cluster_with_nodes $nodes
    
    # 性能测试
    ./benchmark.sh -m cluster -t throughput -c 200 -n 500000
done
```

### 5.3 性能衰减临界点

#### 5.3.1 连接数临界点
- **观察指标**: 当连接数超过1000时，延迟开始显著增加
- **临界表现**: P99延迟从5ms增加到20ms+
- **处理策略**: 使用连接池，限制最大连接数

#### 5.3.2 内存使用临界点
- **观察指标**: 内存使用超过80%时性能下降
- **临界表现**: 频繁的内存回收导致延迟抖动
- **处理策略**: 设置合理的maxmemory和淘汰策略

#### 5.3.3 网络带宽临界点
- **观察指标**: 网络带宽接近上限时
- **临界表现**: 网络延迟增加，超时错误增多
- **处理策略**: 优化数据结构，减少网络传输

### 5.4 不适用场景

#### 5.4.1 实时性要求极高的场景
- **限制**: 延迟要求<1ms的场景
- **原因**: 网络通信和序列化开销
- **替代方案**: 内存数据库或本地缓存

#### 5.4.2 超大单体数据
- **限制**: 单个value超过100MB
- **原因**: 序列化和网络传输开销大
- **替代方案**: 对象存储或分片存储

#### 5.4.3 强一致性事务
- **限制**: 需要ACID事务的场景
- **原因**: Redis事务模型有限
- **替代方案**: 关系型数据库

## 6. 监控指标采集

### 6.1 Redis内置指标

#### 6.1.1 基础性能指标
```bash
# 通过INFO命令获取
redis-cli INFO stats
redis-cli INFO memory
redis-cli INFO replication
redis-cli INFO persistence
```

#### 6.1.2 关键监控指标

| 指标分类 | 关键指标 | 告警阈值 |
|----------|----------|----------|
| 性能 | instantaneous_ops_per_sec | <基准值的50% |
| 内存 | used_memory_rss | >maxmemory的90% |
| 连接 | connected_clients | >maxclients的80% |
| 持久化 | last_save_time | >3600s |
| 错误 | rejected_connections | >0 |

### 6.2 系统级监控

#### 6.2.1 Prometheus监控配置
```yaml
# prometheus.yml
global:
  scrape_interval: 15s

scrape_configs:
  - job_name: 'redis'
    static_configs:
      - targets: ['redis-exporter:9121']
    scrape_interval: 5s
```

#### 6.2.2 关键系统指标

| 指标类型 | 监控项 | 采集频率 |
|----------|--------|----------|
| CPU | user, system, iowait | 5s |
| 内存 | total, used, available | 5s |
| 磁盘 | read/write IOPS, latency | 5s |
| 网络 | bytes/packets in/out | 5s |

### 6.3 自定义监控脚本

```python
# 延迟监控脚本
import redis
import time
import statistics

def monitor_latency(host, port, duration=60):
    r = redis.Redis(host=host, port=port)
    latencies = []
    
    start_time = time.time()
    while time.time() - start_time < duration:
        start = time.time()
        r.ping()
        latency = (time.time() - start) * 1000  # ms
        latencies.append(latency)
        time.sleep(0.1)
    
    return {
        'p50': statistics.median(latencies),
        'p90': statistics.quantiles(latencies, n=10)[8],
        'p99': statistics.quantiles(latencies, n=100)[98],
        'avg': statistics.mean(latencies),
        'max': max(latencies)
    }
```

## 7. 测试执行流程

### 7.1 环境准备
1. 安装Docker和Docker Compose
2. 克隆测试项目代码
3. 配置测试参数
4. 验证网络连通性

### 7.2 执行步骤
1. **启动测试环境**
   ```bash
   cd scripts
   ./start_redis.sh standalone
   ```

2. **执行基础测试**
   ```bash
   ./benchmark.sh -m standalone -t basic
   ```

3. **执行完整测试套件**
   ```bash
   ./run_full_benchmark.sh
   ```

4. **查看测试结果**
   ```bash
   ls -la ../results/
   ```

### 7.3 结果分析
1. 检查测试日志和错误信息
2. 分析性能指标趋势
3. 对比不同模式的表现
4. 生成测试报告

### 7.4 问题排查
1. 检查Docker容器状态
2. 查看Redis日志
3. 验证网络连接
4. 分析资源使用情况

## 8. 测试数据管理

### 8.1 结果存储结构
```
results/
├── full_benchmark_20231215_143022/
│   ├── standalone/
│   │   ├── basic_test/
│   │   ├── throughput_test/
│   │   ├── latency_test/
│   │   ├── concurrent_test/
│   │   ├── large_data_test/
│   │   └── performance_metrics.csv
│   ├── sentinel/
│   └── cluster/
└── comprehensive_report.md
```

### 8.2 数据保留策略
- **测试结果**: 保留3个月
- **监控数据**: 保留1个月  
- **报告文档**: 长期保留
- **原始日志**: 保留1周

### 8.3 数据分析工具
```python
# 性能数据分析脚本
import pandas as pd
import matplotlib.pyplot as plt

def analyze_performance_data(csv_file):
    df = pd.read_csv(csv_file)
    
    # 性能趋势分析
    df['timestamp'] = pd.to_datetime(df['timestamp'])
    
    # 绘制性能图表
    fig, axes = plt.subplots(2, 2, figsize=(15, 10))
    
    # CPU使用率
    axes[0,0].plot(df['timestamp'], df['cpu_percent'])
    axes[0,0].set_title('CPU Usage')
    
    # 内存使用率  
    axes[0,1].plot(df['timestamp'], df['memory_percent'])
    axes[0,1].set_title('Memory Usage')
    
    # Redis OPS
    axes[1,0].plot(df['timestamp'], df['instantaneous_ops_per_sec'])
    axes[1,0].set_title('Redis Operations per Second')
    
    # Redis内存
    axes[1,1].plot(df['timestamp'], df['used_memory']/1024/1024)
    axes[1,1].set_title('Redis Memory Usage (MB)')
    
    plt.tight_layout()
    plt.savefig('performance_analysis.png')
    plt.show()
```

本测试方案提供了全面、系统化的Redis性能测试框架，覆盖了从基础性能到复杂场景的各种测试需求，为Redis在生产环境的部署和优化提供了可靠的数据支持。