// Sample Cluster file for cluster-grep examples

fn connect_db(host: string, port: int) -> int:
    // TODO: add TLS retry backoff
    put "Connecting to " + host + ":" + str(port)
    return 1

fn parse_query(sql: string) -> string:
    // FIXME: handle nested subqueries
    return sql
