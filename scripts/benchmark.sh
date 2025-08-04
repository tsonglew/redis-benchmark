#!/bin/bash

# Redis压测脚本
# 使用方法: ./benchmark.sh [mode] [test_type] [options]
# mode: standalone, sentinel, cluster
# test_type: basic, throughput, latency, concurrent, large_data

set -e

# 默认配置
MODE="standalone"
TEST_TYPE="basic"
CONNECTIONS=50
REQUESTS=100000
DATA_SIZE=64
PIPELINE=1
THREADS=1
KEY_PATTERN="test:key:*"
OUTPUT_DIR="../results"

# 颜色输出
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
NC='\033[0m' # No Color

# 日志函数
log_info() {
    echo -e "${BLUE}[INFO]${NC} $1"
}

log_success() {
    echo -e "${GREEN}[SUCCESS]${NC} $1"
}

log_warning() {
    echo -e "${YELLOW}[WARNING]${NC} $1"
}

log_error() {
    echo -e "${RED}[ERROR]${NC} $1"
}

# 显示帮助信息
show_help() {
    echo "Redis压测脚本"
    echo ""
    echo "使用方法:"
    echo "  ./benchmark.sh [选项]"
    echo ""
    echo "选项:"
    echo "  -m, --mode MODE           Redis模式 (standalone/sentinel/cluster) [默认: standalone]"
    echo "  -t, --test TEST_TYPE      测试类型 (basic/throughput/latency/concurrent/large_data) [默认: basic]"
    echo "  -c, --connections NUM     并发连接数 [默认: 50]"
    echo "  -n, --requests NUM        请求总数 [默认: 100000]"
    echo "  -d, --data-size SIZE      数据大小(字节) [默认: 64]"
    echo "  -P, --pipeline NUM        管道大小 [默认: 1]"
    echo "  --threads NUM             线程数 [默认: 1]"
    echo "  -o, --output DIR          输出目录 [默认: ../results]"
    echo "  -h, --help                显示帮助信息"
    echo ""
    echo "示例:"
    echo "  ./benchmark.sh -m standalone -t throughput -c 100 -n 1000000"
    echo "  ./benchmark.sh -m cluster -t latency -c 50 -d 1024"
    echo "  ./benchmark.sh -m sentinel -t concurrent -c 200 --threads 4"
}

# 解析命令行参数
parse_args() {
    while [[ $# -gt 0 ]]; do
        case $1 in
            -m|--mode)
                MODE="$2"
                shift 2
            ;;
            -t|--test)
                TEST_TYPE="$2"
                shift 2
            ;;
            -c|--connections)
                CONNECTIONS="$2"
                shift 2
            ;;
            -n|--requests)
                REQUESTS="$2"
                shift 2
            ;;
            -d|--data-size)
                DATA_SIZE="$2"
                shift 2
            ;;
            -P|--pipeline)
                PIPELINE="$2"
                shift 2
            ;;
            --threads)
                THREADS="$2"
                shift 2
            ;;
            -o|--output)
                OUTPUT_DIR="$2"
                shift 2
            ;;
            -h|--help)
                show_help
                exit 0
            ;;
            *)
                log_error "未知参数: $1"
                show_help
                exit 1
            ;;
        esac
    done
}

# 获取Redis连接信息
get_redis_config() {
    case $MODE in
        "standalone")
            REDIS_HOST="localhost"
            REDIS_PORT="6379"
        ;;
        "sentinel")
            REDIS_HOST="localhost"
            REDIS_PORT="6379"
            SENTINEL_PORTS="26379,26380,26381"
        ;;
        "cluster")
            REDIS_HOSTS="localhost:7001,localhost:7002,localhost:7003,localhost:7004,localhost:7005,localhost:7006"
        ;;
        *)
            log_error "不支持的Redis模式: $MODE"
            exit 1
        ;;
    esac
}

# 检查Redis连接
check_redis_connection() {
    log_info "检查Redis连接..."
    
    case $MODE in
        "standalone"|"sentinel")
            if ! redis-cli -h $REDIS_HOST -p $REDIS_PORT ping > /dev/null 2>&1; then
                log_error "无法连接到Redis ($REDIS_HOST:$REDIS_PORT)"
                exit 1
            fi
        ;;
        "cluster")
            local first_node=$(echo $REDIS_HOSTS | cut -d',' -f1)
            local host=$(echo $first_node | cut -d':' -f1)
            local port=$(echo $first_node | cut -d':' -f2)
            if ! redis-cli -h $host -p $port ping > /dev/null 2>&1; then
                log_error "无法连接到Redis集群节点 ($host:$port)"
                exit 1
            fi
        ;;
    esac
    
    log_success "Redis连接正常"
}

# 清理测试数据
cleanup_test_data() {
    log_info "清理测试数据..."
    
    case $MODE in
        "standalone"|"sentinel")
            redis-cli -h $REDIS_HOST -p $REDIS_PORT --eval scripts/cleanup.lua , "$KEY_PATTERN"
        ;;
        "cluster")
            local first_node=$(echo $REDIS_HOSTS | cut -d',' -f1)
            local host=$(echo $first_node | cut -d':' -f1)
            local port=$(echo $first_node | cut -d':' -f2)
            redis-cli -h $host -p $port --eval scripts/cleanup.lua , "$KEY_PATTERN"
        ;;
    esac
}

# 基础性能测试
run_basic_test() {
    log_info "运行基础性能测试..."
    
    local timestamp=$(date +%Y%m%d_%H%M%S)
    local result_file="$OUTPUT_DIR/${MODE}_basic_${timestamp}.txt"
    
    case $MODE in
        "standalone"|"sentinel")
            redis-benchmark -h $REDIS_HOST -p $REDIS_PORT \
            -c $CONNECTIONS -n $REQUESTS -d $DATA_SIZE -P $PIPELINE \
            -t set,get,lpush,lpop,sadd,spop,zadd,zpop,hset,hget \
            --csv > "$result_file"
        ;;
        "cluster")
            local first_node=$(echo $REDIS_HOSTS | cut -d',' -f1)
            local host=$(echo $first_node | cut -d':' -f1)
            local port=$(echo $first_node | cut -d':' -f2)
            redis-benchmark -h $host -p $port --cluster \
            -c $CONNECTIONS -n $REQUESTS -d $DATA_SIZE -P $PIPELINE \
            -t set,get,lpush,lpop,sadd,spop,zadd,zpop,hset,hget \
            --csv > "$result_file"
        ;;
    esac
    
    log_success "基础测试完成，结果保存到: $result_file"
}

# 吞吐量测试
run_throughput_test() {
    log_info "运行吞吐量测试..."
    
    local timestamp=$(date +%Y%m%d_%H%M%S)
    local result_file="$OUTPUT_DIR/${MODE}_throughput_${timestamp}.txt"
    
    # 测试不同连接数下的吞吐量
    local connection_counts=(10 50 100 200 500 1000)
    
    echo "connections,set_ops_per_sec,get_ops_per_sec,mixed_ops_per_sec" > "$result_file"
    
    for conn in "${connection_counts[@]}"; do
        log_info "测试连接数: $conn"
        
        case $MODE in
            "standalone"|"sentinel")
                # SET测试
                set_result=$(redis-benchmark -h $REDIS_HOST -p $REDIS_PORT -c $conn -n $REQUESTS -t set -q | grep "requests per second" | awk '{print $1}')
                # GET测试
                get_result=$(redis-benchmark -h $REDIS_HOST -p $REDIS_PORT -c $conn -n $REQUESTS -t get -q | grep "requests per second" | awk '{print $1}')
                # 混合测试
                mixed_result=$(redis-benchmark -h $REDIS_HOST -p $REDIS_PORT -c $conn -n $REQUESTS -t set,get -q | tail -1 | grep "requests per second" | awk '{print $1}')
            ;;
            "cluster")
                local first_node=$(echo $REDIS_HOSTS | cut -d',' -f1)
                local host=$(echo $first_node | cut -d':' -f1)
                local port=$(echo $first_node | cut -d':' -f2)
                set_result=$(redis-benchmark -h $host -p $port --cluster -c $conn -n $REQUESTS -t set -q | grep "requests per second" | awk '{print $1}')
                get_result=$(redis-benchmark -h $host -p $port --cluster -c $conn -n $REQUESTS -t get -q | grep "requests per second" | awk '{print $1}')
                mixed_result=$(redis-benchmark -h $host -p $port --cluster -c $conn -n $REQUESTS -t set,get -q | tail -1 | grep "requests per second" | awk '{print $1}')
            ;;
        esac
        
        echo "$conn,$set_result,$get_result,$mixed_result" >> "$result_file"
    done
    
    log_success "吞吐量测试完成，结果保存到: $result_file"
}

# 延迟测试
run_latency_test() {
    log_info "运行延迟测试..."
    
    local timestamp=$(date +%Y%m%d_%H%M%S)
    local result_file="$OUTPUT_DIR/${MODE}_latency_${timestamp}.txt"
    
    case $MODE in
        "standalone"|"sentinel")
            redis-benchmark -h $REDIS_HOST -p $REDIS_PORT \
            -c $CONNECTIONS -n $REQUESTS -d $DATA_SIZE \
            -t set,get --latency-history -i 1 > "$result_file" &
            
            local bench_pid=$!
            sleep 60  # 运行1分钟
            kill $bench_pid 2>/dev/null || true
        ;;
        "cluster")
            local first_node=$(echo $REDIS_HOSTS | cut -d',' -f1)
            local host=$(echo $first_node | cut -d':' -f1)
            local port=$(echo $first_node | cut -d':' -f2)
            redis-benchmark -h $host -p $port --cluster \
            -c $CONNECTIONS -n $REQUESTS -d $DATA_SIZE \
            -t set,get --latency-history -i 1 > "$result_file" &
            
            local bench_pid=$!
            sleep 60
            kill $bench_pid 2>/dev/null || true
        ;;
    esac
    
    log_success "延迟测试完成，结果保存到: $result_file"
}

# 并发测试
run_concurrent_test() {
    log_info "运行并发测试..."
    
    local timestamp=$(date +%Y%m%d_%H%M%S)
    local result_dir="$OUTPUT_DIR/${MODE}_concurrent_${timestamp}"
    mkdir -p "$result_dir"
    
    # 启动多个并发进程
    local pids=()
    
    for ((i=1; i<=THREADS; i++)); do
        local thread_result="$result_dir/thread_${i}.txt"
        
        case $MODE in
            "standalone"|"sentinel")
                redis-benchmark -h $REDIS_HOST -p $REDIS_PORT \
                -c $((CONNECTIONS/THREADS)) -n $((REQUESTS/THREADS)) \
                -d $DATA_SIZE -t set,get --csv > "$thread_result" &
            ;;
            "cluster")
                local first_node=$(echo $REDIS_HOSTS | cut -d',' -f1)
                local host=$(echo $first_node | cut -d':' -f1)
                local port=$(echo $first_node | cut -d':' -f2)
                redis-benchmark -h $host -p $port --cluster \
                -c $((CONNECTIONS/THREADS)) -n $((REQUESTS/THREADS)) \
                -d $DATA_SIZE -t set,get --csv > "$thread_result" &
            ;;
        esac
        
        pids+=($!)
    done
    
    # 等待所有进程完成
    for pid in "${pids[@]}"; do
        wait $pid
    done
    
    # 合并结果
    python3 scripts/merge_results.py "$result_dir" > "$result_dir/summary.txt"
    
    log_success "并发测试完成，结果保存到: $result_dir"
}

# 大数据测试
run_large_data_test() {
    log_info "运行大数据测试..."
    
    local timestamp=$(date +%Y%m%d_%H%M%S)
    local result_file="$OUTPUT_DIR/${MODE}_large_data_${timestamp}.txt"
    
    # 测试不同数据大小
    local data_sizes=(64 256 1024 4096 16384 65536)
    
    echo "data_size,set_ops_per_sec,get_ops_per_sec" > "$result_file"
    
    for size in "${data_sizes[@]}"; do
        log_info "测试数据大小: ${size} bytes"
        
        case $MODE in
            "standalone"|"sentinel")
                set_result=$(redis-benchmark -h $REDIS_HOST -p $REDIS_PORT -c $CONNECTIONS -n $((REQUESTS/10)) -d $size -t set -q | grep "requests per second" | awk '{print $1}')
                get_result=$(redis-benchmark -h $REDIS_HOST -p $REDIS_PORT -c $CONNECTIONS -n $((REQUESTS/10)) -d $size -t get -q | grep "requests per second" | awk '{print $1}')
            ;;
            "cluster")
                local first_node=$(echo $REDIS_HOSTS | cut -d',' -f1)
                local host=$(echo $first_node | cut -d':' -f1)
                local port=$(echo $first_node | cut -d':' -f2)
                set_result=$(redis-benchmark -h $host -p $port --cluster -c $CONNECTIONS -n $((REQUESTS/10)) -d $size -t set -q | grep "requests per second" | awk '{print $1}')
                get_result=$(redis-benchmark -h $host -p $port --cluster -c $CONNECTIONS -n $((REQUESTS/10)) -d $size -t get -q | grep "requests per second" | awk '{print $1}')
            ;;
        esac
        
        echo "$size,$set_result,$get_result" >> "$result_file"
    done
    
    log_success "大数据测试完成，结果保存到: $result_file"
}

# 主函数
main() {
    log_info "Redis压测脚本启动"
    log_info "参数: mode=$MODE, test_type=$TEST_TYPE, connections=$CONNECTIONS, requests=$REQUESTS"
    
    # 解析参数
    parse_args "$@"
    
    # 创建输出目录
    mkdir -p "$OUTPUT_DIR"
    
    # 获取Redis配置
    get_redis_config
    
    # 检查连接
    check_redis_connection
    
    # 清理测试数据
    cleanup_test_data
    
    # 运行测试
    case $TEST_TYPE in
        "basic")
            run_basic_test
        ;;
        "throughput")
            run_throughput_test
        ;;
        "latency")
            run_latency_test
        ;;
        "concurrent")
            run_concurrent_test
        ;;
        "large_data")
            run_large_data_test
        ;;
        *)
            log_error "不支持的测试类型: $TEST_TYPE"
            show_help
            exit 1
        ;;
    esac
    
    log_success "压测完成!"
}

# 执行主函数
main "$@"

# 大数据测试
run_large_data_test() {
    log_info "运行大数据测试..."
    
    local timestamp=$(date +%Y%m%d_%H%M%S)
    local result_file="$OUTPUT_DIR/${MODE}_large_data_${timestamp}.txt"
    
    # 测试不同数据大小
    local data_sizes=(64 256 1024 4096 16384 65536)
    
    echo "data_size,set_ops_per_sec,get_ops_per_sec" > "$result_file"
    
    for size in "${data_sizes[@]}"; do
        log_info "测试数据大小: ${size} bytes"
        
        case $MODE in
            "standalone"|"sentinel")
                set_result=$(redis-benchmark -h $REDIS_HOST -p $REDIS_PORT -c $CONNECTIONS -n $((REQUESTS/10)) -d $size -t set -q | grep "requests per second" | awk '{print $1}')
                get_result=$(redis-benchmark -h $REDIS_HOST -p $REDIS_PORT -c $CONNECTIONS -n $((REQUESTS/10)) -d $size -t get -q | grep "requests per second" | awk '{print $1}')
                ;;
            "cluster")
                local first_node=$(echo $REDIS_HOSTS | cut -d',' -f1)
                local host=$(echo $first_node | cut -d':' -f1)
                local port=$(echo $first_node | cut -d':' -f2)
                set_result=$(redis-benchmark -h $host -p $port --cluster -c $CONNECTIONS -n $((REQUESTS/10)) -d $size -t set -q | grep "requests per second" | awk '{print $1}')
                get_result=$(redis-benchmark -h $host -p $port --cluster -c $CONNECTIONS -n $((REQUESTS/10)) -d $size -t get -q | grep "requests per second" | awk '{print $1}')
                ;;
        esac
        
        echo "$size,$set_result,$get_result" >> "$result_file"
    done
    
    log_success "大数据测试完成，结果保存到: $result_file"
}

# 主函数
main() {
    log_info "Redis压测脚本启动"
    log_info "参数: mode=$MODE, test_type=$TEST_TYPE, connections=$CONNECTIONS, requests=$REQUESTS"
    
    # 解析参数
    parse_args "$@"
    
    # 创建输出目录
    mkdir -p "$OUTPUT_DIR"
    
    # 获取Redis配置
    get_redis_config
    
    # 检查连接
    check_redis_connection
    
    # 清理测试数据
    cleanup_test_data
    
    # 运行测试
    case $TEST_TYPE in
        "basic")
            run_basic_test
            ;;
        "throughput")
            run_throughput_test
            ;;
        "latency")
            run_latency_test
            ;;
        "concurrent")
            run_concurrent_test
            ;;
        "large_data")
            run_large_data_test
            ;;
        *)
            log_error "不支持的测试类型: $TEST_TYPE"
            show_help
            exit 1
            ;;
    esac
    
    log_success "压测完成!"
}

# 执行主函数
main "$@"