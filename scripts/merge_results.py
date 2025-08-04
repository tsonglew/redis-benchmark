#!/usr/bin/env python3
"""
合并并发测试结果脚本
"""

import os
import sys
import csv
import glob
from collections import defaultdict

def parse_redis_benchmark_csv(file_path):
    """解析redis-benchmark的CSV输出"""
    results = {}
    
    try:
        with open(file_path, 'r') as f:
            reader = csv.reader(f)
            for row in reader:
                if len(row) >= 2:
                    test_name = row[0].strip('"')
                    rps = float(row[1].strip('"'))
                    results[test_name] = rps
    except Exception as e:
        print(f"Error parsing {file_path}: {e}", file=sys.stderr)
    
    return results

def merge_concurrent_results(result_dir):
    """合并并发测试结果"""
    csv_files = glob.glob(os.path.join(result_dir, "thread_*.txt"))
    
    if not csv_files:
        print("No thread result files found", file=sys.stderr)
        return
    
    # 收集所有结果
    all_results = defaultdict(list)
    
    for csv_file in csv_files:
        thread_results = parse_redis_benchmark_csv(csv_file)
        for test_name, rps in thread_results.items():
            all_results[test_name].append(rps)
    
    # 计算统计信息
    print("Redis并发测试结果汇总")
    print("=" * 50)
    print(f"线程数: {len(csv_files)}")
    print(f"测试文件: {len(csv_files)} 个")
    print()
    
    total_ops = 0
    
    for test_name, rps_list in all_results.items():
        total_rps = sum(rps_list)
        avg_rps = total_rps / len(rps_list)
        min_rps = min(rps_list)
        max_rps = max(rps_list)
        
        total_ops += total_rps
        
        print(f"测试: {test_name}")
        print(f"  总吞吐量: {total_rps:,.2f} ops/sec")
        print(f"  平均吞吐量: {avg_rps:,.2f} ops/sec")
        print(f"  最小吞吐量: {min_rps:,.2f} ops/sec")
        print(f"  最大吞吐量: {max_rps:,.2f} ops/sec")
        print(f"  线程详情: {', '.join([f'{rps:,.0f}' for rps in rps_list])}")
        print()
    
    print(f"总体吞吐量: {total_ops:,.2f} ops/sec")
    
    # 生成CSV格式的汇总
    print("\n" + "=" * 50)
    print("CSV格式汇总:")
    print("test_name,total_ops_per_sec,avg_ops_per_sec,min_ops_per_sec,max_ops_per_sec")
    
    for test_name, rps_list in all_results.items():
        total_rps = sum(rps_list)
        avg_rps = total_rps / len(rps_list)
        min_rps = min(rps_list)
        max_rps = max(rps_list)
        print(f"{test_name},{total_rps:.2f},{avg_rps:.2f},{min_rps:.2f},{max_rps:.2f}")

if __name__ == "__main__":
    if len(sys.argv) != 2:
        print("Usage: python3 merge_results.py <result_directory>", file=sys.stderr)
        sys.exit(1)
    
    result_dir = sys.argv[1]
    
    if not os.path.isdir(result_dir):
        print(f"Directory not found: {result_dir}", file=sys.stderr)
        sys.exit(1)
    
    merge_concurrent_results(result_dir)