# Nashville Housing: EDA & ETL
Standardized the Nashville housing dataset on a local PostgreSQL server.
- Built two consumption-ready tables by standardizing 56K+ raw housing records in **PostgreSQL** using the _Bronze-Silver-Gold_ medallion method.
- Used self-joins and partitioned rows within a _CTE_ to achieve 100% property address completeness, resolving 29 missing property addresses and deduplicating 104 records.
