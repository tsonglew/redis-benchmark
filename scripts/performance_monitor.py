#!/usr/bin/env python3
"""
Redis性能监控脚本
收集CPU、内存、网络、磁盘IO等系统指标
"""

import time
import psutil
import redis
import json
import csv
import argparse
import threading
import signal
import sys
from datetime import datetime
from typing import Dict, List, Any

class PerformanceMonitor:
    def __init__(self, redis_config: Dict[str, Any], output_file: str, interval: int = 5):
        self.redis_config = redis_config
        self.output_file = output_file
        self.interval = interval
        self.running = False
        self.data = []
        
        # 初始化Redis连接
        self.init_redis_connection()
        
        # 注册信号处理器
        signal.signal(signal.SIGINT, self.signal_handler)
        signal.signal(signal.SIGTERM, self.signal_handler)
    
    def init_redis_connection(self):
        """初始化Redis连接"""
        try:
            if self.redis_config['mode'] == 'cluster':
                from rediscluster import RedisCluster
                startup_nodes = [
                    {"host": host.split(':')[0], "port": int(host.split(':')[1])}
                    for host in self.redis_config['hosts'].split(',')
                ]
                self.redis_client = RedisCluster(startup_nodes=startup_nodes, decode_responses=True)
            else:
                self.redis_client = redis.Redis(
                    host=self.redis_config['host'],
                    port=self.redis_config['port'],
                    decode_responses=True
                )
            
            # 测试连接
            self.redis_client.ping()
            print(f"Successfully connected to Redis ({self.redis_config['mode']} mode)")
            
        except Exception as e:
            print(f"Failed to connect to Redis: {e}")
            sys.exit(1)
    
    def signal_handler(self, signum, frame):
        """处理中断信号"""
        print("\nReceived interrupt signal, stopping monitor...")
        self.stop()
    
    def get_system_metrics(self) -> Dict[str, Any]:
        """获取系统性能指标"""
        # CPU使用率
        cpu_percent = psutil.cpu_percent(interval=1)
        cpu_count = psutil.cpu_count()
        
        # 内存使用情况
        memory = psutil.virtual_memory()
        
        # 磁盘IO
        disk_io = psutil.disk_io_counters()
        
        # 网络IO
        network_io = psutil.net_io_counters()
        
        return {
            'timestamp': datetime.now().isoformat(),
            'cpu_percent': cpu_percent,
            'cpu_count': cpu_count,
            'memory_total': memory.total,
            'memory_used': memory.used,
            'memory_percent': memory.percent,
            'disk_read_bytes': disk_io.read_bytes if disk_io else 0,
            'disk_write_bytes': disk_io.write_bytes if disk_io else 0,
            'disk_read_count': disk_io.read_count if disk_io else 0,
            'disk_write_count': disk_io.write_count if disk_io else 0,
            'network_bytes_sent': network_io.bytes_sent if network_io else 0,
            'network_bytes_recv': network_io.bytes_recv if network_io else 0,
            'network_packets_sent': network_io.packets_sent if network_io else 0,
            'network_packets_recv': network_io.packets_recv if network_io else 0,
        }
    
    def get_redis_metrics(self) -> Dict[str, Any]:
        """获取Redis性能指标"""
        try:
            info = self.redis_client.info()
            
            return {
                'redis_version': info.get('redis_version', ''),
                'connected_clients': info.get('connected_clients', 0),
                'used_memory': info.get('used_memory', 0),
                'used_memory_rss': info.get('used_memory_rss', 0),
                'used_memory_peak': info.get('used_memory_peak', 0),
                'total_commands_processed': info.get('total_commands_processed', 0),
                'instantaneous_ops_per_sec': info.get('instantaneous_ops_per_sec', 0),
                'instantaneous_input_kbps': info.get('instantaneous_input_kbps', 0),
                'instantaneous_output_kbps': info.get('instantaneous_output_kbps', 0),
                'rejected_connections': info.get('rejected_connections', 0),
                'expired_keys': info.get('expired_keys', 0),
                'evicted_keys': info.get('evicted_keys', 0),
                'keyspace_hits': info.get('keyspace_hits', 0),
                'keyspace_misses': info.get('keyspace_misses', 0),
                'pubsub_channels': info.get('pubsub_channels', 0),
                'pubsub_patterns': info.get('pubsub_patterns', 0),
                'latest_fork_usec': info.get('latest_fork_usec', 0),
                'migrate_cached_sockets': info.get('migrate_cached_sockets', 0),
                'slave_expires_tracked_keys': info.get('slave_expires_tracked_keys', 0),
                'active_defrag_hits': info.get('active_defrag_hits', 0),
                'active_defrag_misses': info.get('active_defrag_misses', 0),
                'active_defrag_key_hits': info.get('active_defrag_key_hits', 0),
                'active_defrag_key_misses': info.get('active_defrag_key_misses', 0),
            }
        except Exception as e:
            print(f"Error getting Redis metrics: {e}")
            return {}
    
    def collect_metrics(self):
        """收集所有性能指标"""
        system_metrics = self.get_system_metrics()
        redis_metrics = self.get_redis_metrics()
        
        # 合并所有指标
        all_metrics = {**system_metrics, **redis_metrics}
        
        return all_metrics
    
    def monitor_loop(self):
        """监控循环"""
        print(f"Starting performance monitoring (interval: {self.interval}s)")
        print(f"Output file: {self.output_file}")
        print("Press Ctrl+C to stop monitoring")
        
        # 初始化CSV文件
        first_metrics = self.collect_metrics()
        fieldnames = list(first_metrics.keys())
        
        with open(self.output_file, 'w', newline='') as csvfile:
            writer = csv.DictWriter(csvfile, fieldnames=fieldnames)
            writer.writeheader()
            writer.writerow(first_metrics)
            csvfile.flush()
        
        self.data.append(first_metrics)
        
        while self.running:
            time.sleep(self.interval)
            
            if not self.running:
                break
            
            try:
                metrics = self.collect_metrics()
                self.data.append(metrics)
                
                # 追加到CSV文件
                with open(self.output_file, 'a', newline='') as csvfile:
                    writer = csv.DictWriter(csvfile, fieldnames=fieldnames)
                    writer.writerow(metrics)
                    csvfile.flush()
                
                # 打印关键指标
                print(f"[{metrics['timestamp']}] "
                      f"CPU: {metrics['cpu_percent']:.1f}% | "
                      f"Memory: {metrics['memory_percent']:.1f}% | "
                      f"Redis Ops/sec: {metrics.get('instantaneous_ops_per_sec', 0)} | "
                      f"Redis Memory: {metrics.get('used_memory', 0) / 1024 / 1024:.1f}MB")
                
            except Exception as e:
                print(f"Error collecting metrics: {e}")
    
    def start(self):
        """开始监控"""
        self.running = True
        self.monitor_loop()
    
    def stop(self):
        """停止监控"""
        self.running = False
        print(f"\nMonitoring stopped. Data saved to: {self.output_file}")
        
        # 生成统计报告
        self.generate_report()
    
    def generate_report(self):
        """生成性能报告"""
        if not self.data:
            return
        
        report_file = self.output_file.replace('.csv', '_report.txt')
        
        with open(report_file, 'w') as f:
            f.write("Redis Performance Monitoring Report\n")
            f.write("=" * 50 + "\n\n")
            
            f.write(f"Monitoring Duration: {len(self.data)} samples ({len(self.data) * self.interval} seconds)\n")
            f.write(f"Sample Interval: {self.interval} seconds\n")
            f.write(f"Redis Mode: {self.redis_config['mode']}\n\n")
            
            # CPU统计
            cpu_values = [d['cpu_percent'] for d in self.data if 'cpu_percent' in d]
            if cpu_values:
                f.write("CPU Usage:\n")
                f.write(f"  Average: {sum(cpu_values) / len(cpu_values):.2f}%\n")
                f.write(f"  Maximum: {max(cpu_values):.2f}%\n")
                f.write(f"  Minimum: {min(cpu_values):.2f}%\n\n")
            
            # 内存统计
            memory_values = [d['memory_percent'] for d in self.data if 'memory_percent' in d]
            if memory_values:
                f.write("Memory Usage:\n")
                f.write(f"  Average: {sum(memory_values) / len(memory_values):.2f}%\n")
                f.write(f"  Maximum: {max(memory_values):.2f}%\n")
                f.write(f"  Minimum: {min(memory_values):.2f}%\n\n")
            
            # Redis OPS统计
            ops_values = [d.get('instantaneous_ops_per_sec', 0) for d in self.data]
            ops_values = [v for v in ops_values if v > 0]
            if ops_values:
                f.write("Redis Operations per Second:\n")
                f.write(f"  Average: {sum(ops_values) / len(ops_values):.2f}\n")
                f.write(f"  Maximum: {max(ops_values):.2f}\n")
                f.write(f"  Minimum: {min(ops_values):.2f}\n\n")
            
            # Redis内存统计
            redis_memory_values = [d.get('used_memory', 0) for d in self.data]
            redis_memory_values = [v for v in redis_memory_values if v > 0]
            if redis_memory_values:
                f.write("Redis Memory Usage:\n")
                f.write(f"  Average: {sum(redis_memory_values) / len(redis_memory_values) / 1024 / 1024:.2f} MB\n")
                f.write(f"  Maximum: {max(redis_memory_values) / 1024 / 1024:.2f} MB\n")
                f.write(f"  Minimum: {min(redis_memory_values) / 1024 / 1024:.2f} MB\n\n")
        
        print(f"Performance report saved to: {report_file}")

def main():
    parser = argparse.ArgumentParser(description='Redis Performance Monitor')
    parser.add_argument('-m', '--mode', choices=['standalone', 'sentinel', 'cluster'], 
                       default='standalone', help='Redis deployment mode')
    parser.add_argument('--host', default='localhost', help='Redis host (for standalone/sentinel)')
    parser.add_argument('--port', type=int, default=6379, help='Redis port (for standalone/sentinel)')
    parser.add_argument('--hosts', help='Redis cluster hosts (comma-separated host:port)')
    parser.add_argument('-o', '--output', default='performance_metrics.csv', help='Output CSV file')
    parser.add_argument('-i', '--interval', type=int, default=5, help='Monitoring interval in seconds')
    
    args = parser.parse_args()
    
    # 构建Redis配置
    redis_config = {
        'mode': args.mode,
        'host': args.host,
        'port': args.port,
    }
    
    if args.mode == 'cluster':
        if not args.hosts:
            redis_config['hosts'] = 'localhost:7001,localhost:7002,localhost:7003,localhost:7004,localhost:7005,localhost:7006'
        else:
            redis_config['hosts'] = args.hosts
    
    # 创建监控器
    monitor = PerformanceMonitor(redis_config, args.output, args.interval)
    
    # 开始监控
    monitor.start()

if __name__ == '__main__':
    main()