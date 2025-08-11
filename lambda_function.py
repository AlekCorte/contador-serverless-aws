import boto3
import os
import json

TABLE_NAME = os.environ['TABLE_NAME']
dynamodb = boto3.resource('dynamodb')
table = dynamodb.Table(TABLE_NAME)

def lambda_handler(event, context):
    response = table.update_item(
        Key={'ID': 'visits'},
        UpdateExpression='ADD hits :incr',
        ExpressionAttributeValues={':incr': 1},
        ReturnValues='UPDATED_NEW'
    )

    visit_count = int(response['Attributes']['hits'])

    svg = f"""
    <svg xmlns="http://www.w3.org/2000/svg" width="160" height="20">
        <rect width="90" height="20" fill="#555"/>
        <rect x="90" width="70" height="20" fill="#4c1"/>
        <rect rx="3" width="160" height="20" fill="transparent"/>
        <g fill="#fff" text-anchor="middle" font-family="Verdana,Geneva,DejaVu Sans,sans-serif" font-size="11">
            <text x="45" y="14">VISITORS</text>
            <text x="125" y="14">{visit_count}</text>
        </g>
    </svg>
    """

    return {
        'statusCode': 200,
        'headers': {
            'Content-Type': 'image/svg+xml',
            'Cache-Control': 'no-cache'
        },
        'body': svg
    }
