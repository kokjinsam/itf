use std::{
    env, fs,
    io::{self, Read},
    process,
};

use itf::{Trace, Value};
use serde_json::{Map, Value as Json, json};

fn main() {
    if let Err(error) = run() {
        eprintln!("{error}");
        process::exit(1);
    }
}

fn run() -> Result<(), Box<dyn std::error::Error>> {
    let input = match env::args().nth(1) {
        Some(path) => fs::read_to_string(path)?,
        None => {
            let mut input = String::new();
            io::stdin().read_to_string(&mut input)?;
            input
        }
    };
    let trace: Trace<Value> = serde_json::from_str(&input)?;
    println!("{}", serde_json::to_string(&canonical(trace))?);
    Ok(())
}

fn canonical(trace: Trace<Value>) -> Json {
    let metadata = compact(serde_json::to_value(trace.meta).expect("metadata serializes"));
    let states = trace.states.into_iter().map(|state| {
        json!({
            "metadata": compact(serde_json::to_value(state.meta).expect("state metadata serializes")),
            "values": canonical_value(state.value)
        })
    }).collect::<Vec<_>>();

    json!({
        "metadata": metadata,
        "params": trace.params,
        "vars": trace.vars,
        "states": states,
        "loop_index": trace.loop_index
    })
}

fn compact(value: Json) -> Json {
    match value {
        Json::Object(object) => Json::Object(
            object
                .into_iter()
                .filter_map(|(key, value)| {
                    (value != Json::Null && value != json!({})).then(|| (key, value))
                })
                .collect(),
        ),
        other => other,
    }
}

fn canonical_value(value: Value) -> Json {
    match value {
        Value::Bool(value) => Json::Bool(value),
        Value::Number(value) => json!(value),
        Value::String(value) => Json::String(value),
        Value::BigInt(value) => json!({"#bigint": value.to_string()}),
        Value::List(values) => Json::Array(values.into_iter().map(canonical_value).collect()),
        Value::Tuple(values) => {
            json!({"#tup": values.into_iter().map(canonical_value).collect::<Vec<_>>() })
        }
        Value::Set(values) => {
            let mut values = values.into_iter().map(canonical_value).collect::<Vec<_>>();
            values.sort_by_key(|value| value.to_string());
            json!({"#set": values})
        }
        Value::Map(entries) => {
            let mut entries = entries
                .into_iter()
                .map(|(key, value)| json!([canonical_value(key), canonical_value(value)]))
                .collect::<Vec<_>>();
            entries.sort_by_key(|entry| entry.to_string());
            json!({"#map": entries})
        }
        Value::Record(record) => Json::Object(
            record
                .into_iter()
                .map(|(key, value)| (key, canonical_value(value)))
                .collect::<Map<_, _>>(),
        ),
        Value::Unserializable(value) => serde_json::to_value(value).expect("value serializes"),
    }
}
